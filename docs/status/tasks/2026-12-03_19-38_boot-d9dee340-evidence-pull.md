# Boot evidence pull: id8 d9dee340 (full: d9dee340a4a849fb871347b9c612b872)

Pulled 2026-12-03 19:38 UTC by scripts/boot-evidence-pull.sh (canonical sections; parameterizes the freeze-27/28 bespoke pulls).
Boot window: 2026-12-01 03:54:16 -> 2026-12-02 14:28:53 (journalctl --list-boots).
Pre-vacuum gate: this file is the docs/status evidence for boot id8 d9dee340 — commit it, then re-run scripts/pre-vacuum-evidence-gate.sh.

## Boot boundary (first 3 / last 12 lines — crash-vs-clean-shutdown discriminator)

### First 3 lines

```
Dec 01 03:54:16 evo-x2 kernel: Linux version 7.3.6 (nixbld@localhost) (gcc (GCC) 16.2.0, GNU ld (GNU Binutils) 2.46) #1-NixOS SMP PREEMPT_DYNAMIC @1795419864
Dec 01 03:54:16 evo-x2 kernel: Command line: initrd=\EFI\nixos\qf7inwllv5hwcph3gf3kbfx34qza0bmg-initrd-linux-7.3.6-initrd.efi init=/nix/store/q0g8bhvcj9jfzx8di472p66kbxgajwym-nixos-system-evo-x2-26.11.20261124.58d0d3e/init iommu.passthrough=0 crash_kexec_post_notifiers tpm.disabled=1 amdgpu.lockup_timeout=30000 amdgpu.gpu_recovery=1 amd_pstate=active amdgpu.ttm.pages_limit=31457280 amd_iommu=on module_blacklist=serial8250 nvme_core.default_ps_max_latency_us=0 console=tty2 console=tty1 delayacct root=fstab loglevel=7 lsm=landlock,yama,bpf crashkernel=512M nmi_watchdog=panic softlockup_panic=1
Dec 01 03:54:16 evo-x2 kernel: x86/split lock detection: #DB: warning on user-space bus_locks
```

### Last 12 lines

```
Dec 02 14:28:52 evo-x2 systemd[1]: discordsync-io-metrics.service: Deactivated successfully.
Dec 02 14:28:52 evo-x2 systemd[1]: Finished DiscordSync unit disk-I/O textfile collector for node_exporter.
Dec 02 14:28:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:28:52 evo-x2 systemd[1]: Finished Memory emergency guard: sacrifice FastFlowLM before the thrash-freeze cliff (MemAvailable/zram thresholds).
Dec 02 14:28:53 evo-x2 systemd[1]: display-watchdog.service: Deactivated successfully.
Dec 02 14:28:53 evo-x2 systemd[1]: Finished Detect dead display (connected but no signal) and recover.
Dec 02 14:28:53 evo-x2 browser-history-server[2606123]: {"time":"2026-12-02T14:28:53.497921085+01:00","level":"INFO","msg":"http request","method":"GET","path":"/metrics","status":200,"duration":5890012,"request_id":"01M8VF36ZK7KZJY764VC008GT9"}
Dec 02 14:28:53 evo-x2 systemd[1]: Starting Memory + I/O pressure (PSI) metrics for node_exporter textfile...
Dec 02 14:28:53 evo-x2 systemd[1]: Starting Kith CRM memory-budget alarm (ledger must fit the unit's budget; no throttling, no swap ping-pong)...
Dec 02 14:28:53 evo-x2 dnsblockd[2536376]: INFO  [12-02|14:28:53] forwarder query failed                  query="example.com. IN A" error="dial tcp 1.1.1.1:853: i/o timeout"
Dec 02 14:28:53 evo-x2 discordsync[74078]: {"time":"2026-12-02T14:28:53.887793939+01:00","level":"INFO","source":{"function":"github.com/larsartmann/DiscordSync/internal/api.traceAwareLogging.func1.1","file":"github.com/larsartmann/DiscordSync/internal/api/middleware.go","line":59},"msg":"request","method":"GET","path":"/health","status":200,"duration":248413,"client_ip":"127.0.0.1","request_id":"6b101d15000068525a341acc6f8e3734","trace_id":"5162bf64643739c5f0c596f6908a633e","span_id":"41644db9283fda96"}
Dec 02 14:28:53 evo-x2 cv[4188086]: INFO  Health check completed overall_status=pass checks_count=45 uptime=6h25m59s
```

## Census

- oom-lines: 0
- oom kill-pass join: 0 killed process(es) — 0 memcg-attested, 0 unit-joined, 0 unresolved
- guard-lines (memory-emergency-guard): 4883
- thermal-THROTTLE-lines: 311
- kernel panic/BUG/oops lines: 0 (real kernel crash signatures only: Oops:, Kernel panic, kernel BUG, BUG:, general protection fault, unable to handle kernel paging request; command-line echoes and [drm] lines are not counted)

## Kernel OOM lines (all)

```
```

## OOM kill-pass join — memcg per killed process (kernel-attested or systemd unit-join, never inferred)

```
```

## memory-emergency-guard lines (all)

```
Dec 01 03:54:24 evo-x2 post-crash-calm-gate[1469]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 5 min ago (window 60 min).
Dec 01 03:55:54 evo-x2 post-crash-calm-gate[32865]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Dec 01 03:56:09 evo-x2 post-crash-calm-gate[36379]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Dec 01 03:56:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:56:24 evo-x2 post-crash-calm-gate[47793]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Dec 01 03:56:39 evo-x2 post-crash-calm-gate[50729]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 7 min ago (window 60 min).
Dec 01 03:56:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:56:54 evo-x2 post-crash-calm-gate[55871]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Dec 01 03:57:09 evo-x2 post-crash-calm-gate[60996]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Dec 01 03:57:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:57:24 evo-x2 post-crash-calm-gate[69593]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Dec 01 03:57:39 evo-x2 post-crash-calm-gate[72034]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 8 min ago (window 60 min).
Dec 01 03:57:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:57:54 evo-x2 post-crash-calm-gate[76008]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Dec 01 03:58:09 evo-x2 post-crash-calm-gate[78955]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Dec 01 03:58:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:58:24 evo-x2 post-crash-calm-gate[83147]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Dec 01 03:58:39 evo-x2 post-crash-calm-gate[85537]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 9 min ago (window 60 min).
Dec 01 03:58:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:58:54 evo-x2 post-crash-calm-gate[90682]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Dec 01 03:59:09 evo-x2 post-crash-calm-gate[97419]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Dec 01 03:59:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:59:27 evo-x2 post-crash-calm-gate[103206]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Dec 01 03:59:42 evo-x2 post-crash-calm-gate[107578]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 10 min ago (window 60 min).
Dec 01 03:59:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 03:59:57 evo-x2 post-crash-calm-gate[113093]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Dec 01 04:00:12 evo-x2 post-crash-calm-gate[117353]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Dec 01 04:00:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:00:25 evo-x2 gatus[103996]: 2026/12/01 04:00:25 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 04:00:27 evo-x2 post-crash-calm-gate[123590]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Dec 01 04:00:42 evo-x2 post-crash-calm-gate[130180]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 11 min ago (window 60 min).
Dec 01 04:00:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:00:57 evo-x2 post-crash-calm-gate[141415]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Dec 01 04:01:12 evo-x2 post-crash-calm-gate[145975]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Dec 01 04:01:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:01:27 evo-x2 post-crash-calm-gate[157450]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Dec 01 04:01:42 evo-x2 post-crash-calm-gate[160601]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 12 min ago (window 60 min).
Dec 01 04:01:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:02:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:02:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:02:57 evo-x2 post-crash-calm-gate[208259]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 14 min ago (window 60 min).
Dec 01 04:03:12 evo-x2 post-crash-calm-gate[212101]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 14 min ago (window 60 min).
Dec 01 04:03:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:03:27 evo-x2 post-crash-calm-gate[219593]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 14 min ago (window 60 min).
Dec 01 04:03:42 evo-x2 post-crash-calm-gate[222799]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 14 min ago (window 60 min).
Dec 01 04:03:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:03:57 evo-x2 post-crash-calm-gate[228846]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 15 min ago (window 60 min).
Dec 01 04:04:12 evo-x2 post-crash-calm-gate[232475]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 15 min ago (window 60 min).
Dec 01 04:04:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:04:27 evo-x2 post-crash-calm-gate[239988]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 15 min ago (window 60 min).
Dec 01 04:04:42 evo-x2 post-crash-calm-gate[244210]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 15 min ago (window 60 min).
Dec 01 04:04:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:04:57 evo-x2 post-crash-calm-gate[257022]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 16 min ago (window 60 min).
Dec 01 04:05:12 evo-x2 post-crash-calm-gate[276815]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 16 min ago (window 60 min).
Dec 01 04:05:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:05:27 evo-x2 post-crash-calm-gate[295821]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 16 min ago (window 60 min).
Dec 01 04:05:42 evo-x2 post-crash-calm-gate[299509]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 16 min ago (window 60 min).
Dec 01 04:05:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:05:57 evo-x2 post-crash-calm-gate[307812]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 17 min ago (window 60 min).
Dec 01 04:06:12 evo-x2 post-crash-calm-gate[313505]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 17 min ago (window 60 min).
Dec 01 04:06:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:06:27 evo-x2 post-crash-calm-gate[326154]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 17 min ago (window 60 min).
Dec 01 04:06:42 evo-x2 post-crash-calm-gate[340180]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 17 min ago (window 60 min).
Dec 01 04:06:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:06:57 evo-x2 post-crash-calm-gate[371902]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 18 min ago (window 60 min).
Dec 01 04:07:12 evo-x2 post-crash-calm-gate[385593]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 18 min ago (window 60 min).
Dec 01 04:07:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:07:27 evo-x2 post-crash-calm-gate[399086]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 18 min ago (window 60 min).
Dec 01 04:07:42 evo-x2 post-crash-calm-gate[408272]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 18 min ago (window 60 min).
Dec 01 04:07:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:07:57 evo-x2 post-crash-calm-gate[423977]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 19 min ago (window 60 min).
Dec 01 04:08:12 evo-x2 post-crash-calm-gate[430478]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 19 min ago (window 60 min).
Dec 01 04:08:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:08:27 evo-x2 post-crash-calm-gate[441432]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 19 min ago (window 60 min).
Dec 01 04:08:42 evo-x2 post-crash-calm-gate[452655]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 19 min ago (window 60 min).
Dec 01 04:08:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:08:57 evo-x2 post-crash-calm-gate[466203]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 20 min ago (window 60 min).
Dec 01 04:09:12 evo-x2 post-crash-calm-gate[474524]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 20 min ago (window 60 min).
Dec 01 04:09:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:09:27 evo-x2 post-crash-calm-gate[482493]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 20 min ago (window 60 min).
Dec 01 04:09:42 evo-x2 post-crash-calm-gate[485188]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 20 min ago (window 60 min).
Dec 01 04:09:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:09:57 evo-x2 post-crash-calm-gate[492895]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 21 min ago (window 60 min).
Dec 01 04:10:12 evo-x2 post-crash-calm-gate[502100]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 21 min ago (window 60 min).
Dec 01 04:10:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:10:27 evo-x2 post-crash-calm-gate[514370]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 21 min ago (window 60 min).
Dec 01 04:10:42 evo-x2 post-crash-calm-gate[524350]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 21 min ago (window 60 min).
Dec 01 04:10:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:10:57 evo-x2 post-crash-calm-gate[549967]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 22 min ago (window 60 min).
Dec 01 04:11:12 evo-x2 post-crash-calm-gate[572443]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 22 min ago (window 60 min).
Dec 01 04:11:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:11:27 evo-x2 post-crash-calm-gate[596206]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 22 min ago (window 60 min).
Dec 01 04:11:42 evo-x2 post-crash-calm-gate[601777]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 22 min ago (window 60 min).
Dec 01 04:11:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:11:57 evo-x2 post-crash-calm-gate[613411]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 23 min ago (window 60 min).
Dec 01 04:12:17 evo-x2 post-crash-calm-gate[622829]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 23 min ago (window 60 min).
Dec 01 04:12:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:12:32 evo-x2 post-crash-calm-gate[663410]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 23 min ago (window 60 min).
Dec 01 04:12:47 evo-x2 post-crash-calm-gate[685951]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 23 min ago (window 60 min).
Dec 01 04:12:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:13:02 evo-x2 post-crash-calm-gate[713365]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 24 min ago (window 60 min).
Dec 01 04:13:17 evo-x2 post-crash-calm-gate[721651]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 24 min ago (window 60 min).
Dec 01 04:13:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:13:32 evo-x2 post-crash-calm-gate[732061]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 24 min ago (window 60 min).
Dec 01 04:13:47 evo-x2 post-crash-calm-gate[738022]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 24 min ago (window 60 min).
Dec 01 04:13:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:14:02 evo-x2 post-crash-calm-gate[753603]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 25 min ago (window 60 min).
Dec 01 04:14:17 evo-x2 post-crash-calm-gate[766171]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 25 min ago (window 60 min).
Dec 01 04:14:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:14:32 evo-x2 post-crash-calm-gate[796455]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 25 min ago (window 60 min).
Dec 01 04:14:47 evo-x2 post-crash-calm-gate[819679]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 25 min ago (window 60 min).
Dec 01 04:14:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:15:01 evo-x2 btrbk-admission[830147]: REFUSE: btrbk-root — memory-emergency-guard tripped 26 min ago (window 60 min).
Dec 01 04:15:02 evo-x2 post-crash-calm-gate[830565]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 26 min ago (window 60 min).
Dec 01 04:15:17 evo-x2 post-crash-calm-gate[833554]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 26 min ago (window 60 min).
Dec 01 04:15:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:15:32 evo-x2 post-crash-calm-gate[842036]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 26 min ago (window 60 min).
Dec 01 04:15:47 evo-x2 post-crash-calm-gate[846006]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 26 min ago (window 60 min).
Dec 01 04:15:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:16:02 evo-x2 post-crash-calm-gate[853366]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 27 min ago (window 60 min).
Dec 01 04:16:17 evo-x2 post-crash-calm-gate[859038]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 27 min ago (window 60 min).
Dec 01 04:16:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:16:32 evo-x2 post-crash-calm-gate[869089]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 27 min ago (window 60 min).
Dec 01 04:16:47 evo-x2 post-crash-calm-gate[871409]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 27 min ago (window 60 min).
Dec 01 04:16:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:17:04 evo-x2 post-crash-calm-gate[882138]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 28 min ago (window 60 min).
Dec 01 04:17:19 evo-x2 post-crash-calm-gate[887700]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 28 min ago (window 60 min).
Dec 01 04:17:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:17:34 evo-x2 post-crash-calm-gate[897847]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 28 min ago (window 60 min).
Dec 01 04:17:49 evo-x2 post-crash-calm-gate[907207]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 28 min ago (window 60 min).
Dec 01 04:17:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:18:04 evo-x2 post-crash-calm-gate[914601]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 29 min ago (window 60 min).
Dec 01 04:18:19 evo-x2 post-crash-calm-gate[926696]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 29 min ago (window 60 min).
Dec 01 04:18:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:18:34 evo-x2 post-crash-calm-gate[937671]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 29 min ago (window 60 min).
Dec 01 04:18:49 evo-x2 post-crash-calm-gate[940348]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 29 min ago (window 60 min).
Dec 01 04:18:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:19:04 evo-x2 post-crash-calm-gate[950606]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 30 min ago (window 60 min).
Dec 01 04:19:19 evo-x2 post-crash-calm-gate[954037]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 30 min ago (window 60 min).
Dec 01 04:19:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:19:34 evo-x2 post-crash-calm-gate[960170]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 30 min ago (window 60 min).
Dec 01 04:19:49 evo-x2 post-crash-calm-gate[963207]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 30 min ago (window 60 min).
Dec 01 04:19:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:20:04 evo-x2 post-crash-calm-gate[969533]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 31 min ago (window 60 min).
Dec 01 04:20:19 evo-x2 post-crash-calm-gate[972709]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 31 min ago (window 60 min).
Dec 01 04:20:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:20:34 evo-x2 post-crash-calm-gate[987231]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 31 min ago (window 60 min).
Dec 01 04:20:49 evo-x2 post-crash-calm-gate[992085]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 31 min ago (window 60 min).
Dec 01 04:20:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:21:04 evo-x2 post-crash-calm-gate[1003790]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 32 min ago (window 60 min).
Dec 01 04:21:20 evo-x2 post-crash-calm-gate[1013450]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 32 min ago (window 60 min).
Dec 01 04:21:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:21:35 evo-x2 post-crash-calm-gate[1022320]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 32 min ago (window 60 min).
Dec 01 04:21:50 evo-x2 post-crash-calm-gate[1025696]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 32 min ago (window 60 min).
Dec 01 04:21:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:22:05 evo-x2 post-crash-calm-gate[1036050]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 33 min ago (window 60 min).
Dec 01 04:22:20 evo-x2 post-crash-calm-gate[1039884]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 33 min ago (window 60 min).
Dec 01 04:22:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:22:35 evo-x2 post-crash-calm-gate[1046131]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 33 min ago (window 60 min).
Dec 01 04:22:53 evo-x2 post-crash-calm-gate[1060894]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 33 min ago (window 60 min).
Dec 01 04:22:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:23:08 evo-x2 post-crash-calm-gate[1077972]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 34 min ago (window 60 min).
Dec 01 04:23:33 evo-x2 post-crash-calm-gate[1082573]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 34 min ago (window 60 min).
Dec 01 04:23:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:23:48 evo-x2 post-crash-calm-gate[1110390]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 34 min ago (window 60 min).
Dec 01 04:23:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:24:03 evo-x2 post-crash-calm-gate[1130337]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 35 min ago (window 60 min).
Dec 01 04:24:16 evo-x2 btrfs-gc-admission[1135927]: REFUSE: btrfs-compsize — memory-emergency-guard tripped 35 min ago (window 60 min).
Dec 01 04:24:18 evo-x2 post-crash-calm-gate[1137223]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 35 min ago (window 60 min).
Dec 01 04:24:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:24:33 evo-x2 post-crash-calm-gate[1146004]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 35 min ago (window 60 min).
Dec 01 04:24:48 evo-x2 post-crash-calm-gate[1149956]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 35 min ago (window 60 min).
Dec 01 04:24:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:25:00 evo-x2 btrbk-admission[1160565]: REFUSE: btrbk-projects — memory-emergency-guard tripped 36 min ago (window 60 min).
Dec 01 04:25:03 evo-x2 post-crash-calm-gate[1162324]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 36 min ago (window 60 min).
Dec 01 04:25:18 evo-x2 post-crash-calm-gate[1166191]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 36 min ago (window 60 min).
Dec 01 04:25:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:25:33 evo-x2 post-crash-calm-gate[1172496]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 36 min ago (window 60 min).
Dec 01 04:25:48 evo-x2 post-crash-calm-gate[1177295]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 36 min ago (window 60 min).
Dec 01 04:25:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:26:03 evo-x2 post-crash-calm-gate[1187666]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 37 min ago (window 60 min).
Dec 01 04:26:18 evo-x2 post-crash-calm-gate[1196464]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 37 min ago (window 60 min).
Dec 01 04:26:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:26:33 evo-x2 post-crash-calm-gate[1206971]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 37 min ago (window 60 min).
Dec 01 04:26:48 evo-x2 post-crash-calm-gate[1210305]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 37 min ago (window 60 min).
Dec 01 04:26:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:27:03 evo-x2 post-crash-calm-gate[1220040]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 38 min ago (window 60 min).
Dec 01 04:27:18 evo-x2 post-crash-calm-gate[1223354]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 38 min ago (window 60 min).
Dec 01 04:27:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:27:33 evo-x2 post-crash-calm-gate[1229262]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 38 min ago (window 60 min).
Dec 01 04:27:48 evo-x2 post-crash-calm-gate[1231964]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 38 min ago (window 60 min).
Dec 01 04:27:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:28:03 evo-x2 post-crash-calm-gate[1238233]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 39 min ago (window 60 min).
Dec 01 04:28:18 evo-x2 post-crash-calm-gate[1243917]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 39 min ago (window 60 min).
Dec 01 04:28:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:28:33 evo-x2 post-crash-calm-gate[1252437]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 39 min ago (window 60 min).
Dec 01 04:28:48 evo-x2 post-crash-calm-gate[1255929]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 39 min ago (window 60 min).
Dec 01 04:28:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:29:04 evo-x2 post-crash-calm-gate[1275118]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 40 min ago (window 60 min).
Dec 01 04:29:19 evo-x2 post-crash-calm-gate[1289218]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 40 min ago (window 60 min).
Dec 01 04:29:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:29:34 evo-x2 post-crash-calm-gate[1297095]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 40 min ago (window 60 min).
Dec 01 04:29:49 evo-x2 post-crash-calm-gate[1304901]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 40 min ago (window 60 min).
Dec 01 04:29:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:30:04 evo-x2 post-crash-calm-gate[1318797]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 41 min ago (window 60 min).
Dec 01 04:30:19 evo-x2 post-crash-calm-gate[1323728]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 41 min ago (window 60 min).
Dec 01 04:30:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:30:34 evo-x2 post-crash-calm-gate[1334155]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 41 min ago (window 60 min).
Dec 01 04:30:49 evo-x2 post-crash-calm-gate[1338938]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 41 min ago (window 60 min).
Dec 01 04:30:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:31:11 evo-x2 post-crash-calm-gate[1365438]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 42 min ago (window 60 min).
Dec 01 04:31:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:31:26 evo-x2 post-crash-calm-gate[1397152]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 42 min ago (window 60 min).
Dec 01 04:31:41 evo-x2 post-crash-calm-gate[1403108]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 42 min ago (window 60 min).
Dec 01 04:31:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:31:56 evo-x2 post-crash-calm-gate[1412055]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 43 min ago (window 60 min).
Dec 01 04:32:11 evo-x2 post-crash-calm-gate[1415892]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 43 min ago (window 60 min).
Dec 01 04:32:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:32:26 evo-x2 post-crash-calm-gate[1421252]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 43 min ago (window 60 min).
Dec 01 04:32:47 evo-x2 post-crash-calm-gate[1427074]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 43 min ago (window 60 min).
Dec 01 04:32:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:33:03 evo-x2 post-crash-calm-gate[1443003]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 44 min ago (window 60 min).
Dec 01 04:33:18 evo-x2 post-crash-calm-gate[1446132]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 44 min ago (window 60 min).
Dec 01 04:33:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:33:33 evo-x2 post-crash-calm-gate[1452109]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 44 min ago (window 60 min).
Dec 01 04:33:48 evo-x2 post-crash-calm-gate[1454886]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 44 min ago (window 60 min).
Dec 01 04:33:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:34:03 evo-x2 post-crash-calm-gate[1460523]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 45 min ago (window 60 min).
Dec 01 04:34:18 evo-x2 post-crash-calm-gate[1468255]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 45 min ago (window 60 min).
Dec 01 04:34:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:34:33 evo-x2 post-crash-calm-gate[1478987]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 45 min ago (window 60 min).
Dec 01 04:34:48 evo-x2 post-crash-calm-gate[1482059]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 45 min ago (window 60 min).
Dec 01 04:34:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:35:03 evo-x2 post-crash-calm-gate[1493405]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 46 min ago (window 60 min).
Dec 01 04:35:18 evo-x2 post-crash-calm-gate[1500480]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 46 min ago (window 60 min).
Dec 01 04:35:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:35:33 evo-x2 post-crash-calm-gate[1510281]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 46 min ago (window 60 min).
Dec 01 04:35:48 evo-x2 post-crash-calm-gate[1514668]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 46 min ago (window 60 min).
Dec 01 04:35:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:36:03 evo-x2 post-crash-calm-gate[1521279]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 47 min ago (window 60 min).
Dec 01 04:36:18 evo-x2 post-crash-calm-gate[1527031]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 47 min ago (window 60 min).
Dec 01 04:36:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:36:33 evo-x2 post-crash-calm-gate[1537510]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 47 min ago (window 60 min).
Dec 01 04:36:48 evo-x2 post-crash-calm-gate[1540536]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 47 min ago (window 60 min).
Dec 01 04:36:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:37:03 evo-x2 post-crash-calm-gate[1550260]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 48 min ago (window 60 min).
Dec 01 04:37:18 evo-x2 post-crash-calm-gate[1552810]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 48 min ago (window 60 min).
Dec 01 04:37:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:37:33 evo-x2 post-crash-calm-gate[1559504]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 48 min ago (window 60 min).
Dec 01 04:37:49 evo-x2 post-crash-calm-gate[1575625]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 48 min ago (window 60 min).
Dec 01 04:37:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:38:04 evo-x2 post-crash-calm-gate[1586856]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 49 min ago (window 60 min).
Dec 01 04:38:19 evo-x2 post-crash-calm-gate[1599224]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 49 min ago (window 60 min).
Dec 01 04:38:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:38:34 evo-x2 post-crash-calm-gate[1619239]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 49 min ago (window 60 min).
Dec 01 04:38:48 evo-x2 post-crash-calm-gate[1621965]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 49 min ago (window 60 min).
Dec 01 04:38:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:39:03 evo-x2 post-crash-calm-gate[1632312]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 50 min ago (window 60 min).
Dec 01 04:39:18 evo-x2 post-crash-calm-gate[1635275]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 50 min ago (window 60 min).
Dec 01 04:39:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:39:33 evo-x2 post-crash-calm-gate[1641280]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 50 min ago (window 60 min).
Dec 01 04:39:48 evo-x2 post-crash-calm-gate[1643958]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 50 min ago (window 60 min).
Dec 01 04:39:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:40:03 evo-x2 post-crash-calm-gate[1653707]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 51 min ago (window 60 min).
Dec 01 04:40:18 evo-x2 post-crash-calm-gate[1669275]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 51 min ago (window 60 min).
Dec 01 04:40:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:40:33 evo-x2 post-crash-calm-gate[1676055]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 51 min ago (window 60 min).
Dec 01 04:40:48 evo-x2 post-crash-calm-gate[1679549]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 51 min ago (window 60 min).
Dec 01 04:40:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:41:03 evo-x2 post-crash-calm-gate[1690934]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 52 min ago (window 60 min).
Dec 01 04:41:18 evo-x2 post-crash-calm-gate[1696572]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 52 min ago (window 60 min).
Dec 01 04:41:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:41:33 evo-x2 post-crash-calm-gate[1707614]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 52 min ago (window 60 min).
Dec 01 04:41:48 evo-x2 post-crash-calm-gate[1709745]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 52 min ago (window 60 min).
Dec 01 04:41:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:42:03 evo-x2 post-crash-calm-gate[1716380]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 53 min ago (window 60 min).
Dec 01 04:42:18 evo-x2 post-crash-calm-gate[1718993]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 53 min ago (window 60 min).
Dec 01 04:42:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:42:33 evo-x2 post-crash-calm-gate[1725455]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 53 min ago (window 60 min).
Dec 01 04:42:48 evo-x2 post-crash-calm-gate[1727910]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 53 min ago (window 60 min).
Dec 01 04:42:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:43:03 evo-x2 post-crash-calm-gate[1739232]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 54 min ago (window 60 min).
Dec 01 04:43:18 evo-x2 post-crash-calm-gate[1741870]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 54 min ago (window 60 min).
Dec 01 04:43:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:43:33 evo-x2 post-crash-calm-gate[1748419]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 54 min ago (window 60 min).
Dec 01 04:43:48 evo-x2 post-crash-calm-gate[1751050]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 54 min ago (window 60 min).
Dec 01 04:43:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:44:03 evo-x2 post-crash-calm-gate[1759814]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 55 min ago (window 60 min).
Dec 01 04:44:18 evo-x2 post-crash-calm-gate[1762783]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 55 min ago (window 60 min).
Dec 01 04:44:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:44:33 evo-x2 post-crash-calm-gate[1768898]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 55 min ago (window 60 min).
Dec 01 04:44:48 evo-x2 post-crash-calm-gate[1771152]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 55 min ago (window 60 min).
Dec 01 04:44:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:45:00 evo-x2 btrbk-admission[1778089]: REFUSE: btrbk-pool — memory-emergency-guard tripped 56 min ago (window 60 min).
Dec 01 04:45:03 evo-x2 post-crash-calm-gate[1781944]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 56 min ago (window 60 min).
Dec 01 04:45:18 evo-x2 post-crash-calm-gate[1784797]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 56 min ago (window 60 min).
Dec 01 04:45:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:45:33 evo-x2 post-crash-calm-gate[1791729]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 56 min ago (window 60 min).
Dec 01 04:45:48 evo-x2 post-crash-calm-gate[1794873]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 56 min ago (window 60 min).
Dec 01 04:45:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:46:03 evo-x2 post-crash-calm-gate[1801835]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 57 min ago (window 60 min).
Dec 01 04:46:18 evo-x2 post-crash-calm-gate[1808904]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 57 min ago (window 60 min).
Dec 01 04:46:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:46:33 evo-x2 post-crash-calm-gate[1819174]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 57 min ago (window 60 min).
Dec 01 04:46:48 evo-x2 post-crash-calm-gate[1823786]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 57 min ago (window 60 min).
Dec 01 04:47:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:47:03 evo-x2 post-crash-calm-gate[1836215]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 58 min ago (window 60 min).
Dec 01 04:47:18 evo-x2 post-crash-calm-gate[1839796]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 58 min ago (window 60 min).
Dec 01 04:47:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:47:34 evo-x2 post-crash-calm-gate[1847875]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 58 min ago (window 60 min).
Dec 01 04:47:49 evo-x2 post-crash-calm-gate[1850947]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 58 min ago (window 60 min).
Dec 01 04:48:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:48:04 evo-x2 post-crash-calm-gate[1857898]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 59 min ago (window 60 min).
Dec 01 04:48:19 evo-x2 post-crash-calm-gate[1863004]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 59 min ago (window 60 min).
Dec 01 04:48:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:48:34 evo-x2 post-crash-calm-gate[1875679]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 59 min ago (window 60 min).
Dec 01 04:48:49 evo-x2 post-crash-calm-gate[1893718]: REFUSE: post-crash-calm-gate — memory-emergency-guard tripped 59 min ago (window 60 min).
Dec 01 04:49:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:49:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:50:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:50:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:51:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:51:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:52:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:52:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:53:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:53:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:54:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:54:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:55:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:55:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:56:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:56:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:57:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:57:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:58:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:58:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:59:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 04:59:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:00:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:00:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:01:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:01:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:02:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:02:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:03:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:03:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:04:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:04:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:05:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:05:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:06:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:06:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:07:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:07:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:08:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:08:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:09:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:09:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:10:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:10:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:11:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:11:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:12:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:12:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:13:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:13:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:14:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:14:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:15:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:15:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:16:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:16:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:17:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:17:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:18:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:18:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:19:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:19:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:20:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:20:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:21:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:21:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:22:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:22:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:23:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:23:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:24:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:24:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:25:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:25:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:26:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:26:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:27:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:27:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:28:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:28:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:29:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:29:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:30:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:30:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:31:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:31:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:32:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:32:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:33:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:33:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:34:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:34:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:35:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:35:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:36:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:36:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:37:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:37:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:38:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:38:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:39:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:39:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:40:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:40:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:41:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:41:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:42:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:42:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:43:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:43:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:44:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:44:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:45:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:45:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:46:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:46:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:47:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:47:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:48:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:48:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:49:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:49:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:50:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:50:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:51:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:51:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:52:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:52:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:53:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:53:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:54:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:54:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:55:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:55:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:56:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:56:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:57:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:57:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:58:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:58:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:59:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 05:59:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:00:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:00:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:01:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:01:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:02:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:02:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:03:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:03:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:04:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:04:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:05:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:05:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:06:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:06:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:07:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:07:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:08:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:08:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:09:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:09:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:10:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:10:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:11:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:11:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:12:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:12:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:13:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:13:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:14:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:14:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:15:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:15:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:16:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:16:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:17:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:17:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:18:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:18:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:19:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:19:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:20:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:20:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:21:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:21:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:22:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:22:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:23:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:23:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:24:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:24:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:25:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:25:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:26:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:26:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:27:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:27:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:28:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:28:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:29:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:29:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:30:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:30:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:31:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:31:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:32:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:32:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:33:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:33:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:34:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:34:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:35:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:35:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:36:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:36:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:37:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:37:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:38:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:38:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:39:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:39:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:40:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:40:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:41:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:41:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:42:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:42:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:43:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:43:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:44:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:44:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:45:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:45:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:46:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:46:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:47:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:47:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:48:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:48:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:49:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:49:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:50:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:50:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:51:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:51:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:52:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:52:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:53:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:53:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:54:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:54:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:55:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:55:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:56:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:56:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:57:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:57:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:58:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:58:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:59:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 06:59:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:00:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:00:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:01:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:01:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:02:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:02:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:03:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:03:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:04:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:04:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:05:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:05:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:06:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:06:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:07:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:07:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:08:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:08:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:09:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:09:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:10:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:10:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:11:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:11:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:12:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:12:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:13:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:13:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:14:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:14:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:15:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:15:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:16:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:16:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:17:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:17:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:18:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:18:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:19:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:19:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:20:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:20:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:21:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:21:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:22:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:22:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:23:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:24:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:24:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:25:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:25:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:26:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:26:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:27:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:27:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:28:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:28:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:29:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:29:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:30:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:30:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:31:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:31:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:32:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:32:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:33:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:33:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:34:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:34:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:35:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:35:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:36:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:36:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:37:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:37:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:38:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:38:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:39:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:39:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:40:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:40:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:41:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:41:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:42:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:42:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:43:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:43:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:44:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:44:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:45:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:45:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:46:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:46:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:47:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:47:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:48:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:48:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:49:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:49:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:50:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:50:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:51:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:51:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:52:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:52:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:53:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:53:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:54:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:54:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:55:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:55:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:56:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:56:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:57:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:57:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:58:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:58:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:59:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 07:59:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:00:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:00:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:01:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:01:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:02:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:02:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:03:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:03:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:04:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:04:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:05:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:05:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:06:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:06:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:07:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:07:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:08:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:09:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:09:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:09:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:10:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:11:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:11:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:12:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:12:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:13:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:13:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:14:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:14:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:15:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:15:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:16:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:16:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:17:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:17:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:18:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:18:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:19:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:19:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:20:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:20:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:21:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:21:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:22:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:22:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:23:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:23:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:24:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:24:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:25:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:25:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:26:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:26:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:27:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:27:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:28:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:28:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:29:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:29:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:30:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:30:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:31:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:31:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:32:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:32:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:33:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:33:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:34:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:34:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:35:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:35:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:36:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:36:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:37:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:37:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:38:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:38:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:39:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:39:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:40:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:40:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:41:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:41:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:42:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:42:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:43:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:43:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:44:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:44:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:45:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:45:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:46:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:46:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:47:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:47:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:48:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:48:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:49:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:49:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:50:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:50:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:51:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:51:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:52:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:52:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:53:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:53:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:54:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:54:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:55:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:55:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:56:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:56:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:57:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:57:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:58:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:58:53 evo-x2 memory-emergency-guard-check[281174]: MEMORY EMERGENCY: MemAvailable=4.9% below absolute floor — stopping the I/O churn units to relieve pressure (no socket or sacrifice unit is configured: observe-only mode; 2026-08-22 incident class).
Dec 01 08:58:57 evo-x2 memory-emergency-guard-check[281174]: MEMORY EMERGENCY action taken: I/O churn units only (no socket or sacrifice unit is configured: observe-only mode) (trip #13977, zone 1) — top io since last trip: system.slice +2626054MB, system.slice/overview.service +1072992MB, user.slice +195399MB
Dec 01 08:58:57 evo-x2 memory-emergency-guard-check[281174]: GUARD CHURN-REARM HELD: io PSI some avg60=5.84% is under the 40% bar but the churn units were stopped 0s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 01 08:58:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:58:57 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.520s CPU time over 4.020s wall clock time, 22M memory peak, 968K read from disk, 224K written to disk.
Dec 01 08:59:23 evo-x2 memory-emergency-guard-check[306499]: MEMORY EMERGENCY still active (MemAvailable=1.1% below absolute floor) but action cooldown active (30s < 600s, 570s remaining; last trip zone=1) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 01 08:59:23 evo-x2 memory-emergency-guard-check[306499]: GUARD CHURN-REARM HELD: io PSI some avg60=9.62% is under the 40% bar but the churn units were stopped 30s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 01 08:59:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 08:59:53 evo-x2 memory-emergency-guard-check[330479]: GUARD CHURN-REARM HELD: io PSI some avg60=23.97% is under the 40% bar but the churn units were stopped 60s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 01 08:59:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:00:23 evo-x2 memory-emergency-guard-check[345743]: GUARD CHURN-REARM HELD: io PSI some avg60=34.89% is under the 40% bar but the churn units were stopped 90s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 01 09:00:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:00:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:01:26 evo-x2 memory-emergency-guard-check[378771]: MEMORY EMERGENCY IO-TOP (trip #13978, zone 6, 3s sample): system.slice @429MB/s [slice], system.slice/system-health-metrics.service @238MB/s [pattern], system.slice/overview.service @64MB/s [no pattern], system.slice/usb-flap-metrics.service @56MB/s [no pattern], user.slice @34MB/s [slice], user.slice/user-1000.slice @34MB/s [slice]
Dec 01 09:01:26 evo-x2 memory-emergency-guard-check[378771]: IO-PAUSE skip: pgid 374539 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (12 groups in this cgroup)
Dec 01 09:01:26 evo-x2 memory-emergency-guard-check[378771]: MEMORY EMERGENCY IO-PAUSE (trip #13978, zone 6): SIGSTOPped 8 headless driver process group(s) 375704 375706 375712 375717 375724 375726 375727 375734 [drivers: system.slice/system-health-metrics.service(pgid 375704, D 8/8) system.slice/system-health-metrics.service(pgid 375706, D 7/8) system.slice/system-health-metrics.service(pgid 375712, D 8/8) system.slice/system-health-metrics.service(pgid 375717, D 7/8) system.slice/system-health-metrics.service(pgid 375724, D 8/8) system.slice/system-health-metrics.service(pgid 375726, D 8/8) system.slice/system-health-metrics.service(pgid 375727, D 8/8) system.slice/system-health-metrics.service(pgid 375734, D 8/8) ] — sockets stay SERVING; attribution: system.slice +45053MB, user.slice +8494MB, user.slice/user-1000.slice +8002MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s; the pause cap (8 groups) is reached, further drivers stay running until a later trip
Dec 01 09:01:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:01:26 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.304s CPU time over 3.781s wall clock time, 23.2M memory peak, 20K read from disk, 344K written to disk.
Dec 01 09:01:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:02:24 evo-x2 memory-emergency-guard-check[422000]: MEMORY EMERGENCY io drained (io PSI some avg60=35.14% < 40%) — churn units re-armed (re-arm #625)
Dec 01 09:02:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:02:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:03:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:03:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:04:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:04:26 evo-x2 gatus[103996]: 2026/12/01 09:04:26 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 09:04:26 evo-x2 gatus[103996]: 2026/12/01 09:04:26 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 09:04:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:05:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:05:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:06:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:06:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:07:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:07:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:08:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:08:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:09:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:10:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:10:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:11:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:11:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:12:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:12:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:12:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:13:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:13:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:14:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:14:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:15:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:15:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:16:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:17:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:17:35 evo-x2 memory-emergency-guard-check[1248019]: MEMORY EMERGENCY: MemAvailable=2.5% below absolute floor — stopping the I/O churn units to relieve pressure (no socket or sacrifice unit is configured: observe-only mode; 2026-08-22 incident class).
Dec 01 09:17:35 evo-x2 memory-emergency-guard-check[1248019]: MEMORY EMERGENCY action taken: I/O churn units only (no socket or sacrifice unit is configured: observe-only mode) (trip #13979, zone 1) — top io since last trip: system.slice +157923MB, system.slice/overview.service +48314MB, user.slice +28745MB
Dec 01 09:17:35 evo-x2 memory-emergency-guard-check[1248019]: GUARD CHURN-REARM HELD: io PSI some avg60=29.93% is under the 40% bar but the churn units were stopped 0s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 01 09:17:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:17:34 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.911s CPU time over 4.482s wall clock time, 21.8M memory peak, 628K read from disk, 224K written to disk.
Dec 01 09:18:02 evo-x2 memory-emergency-guard-check[1273349]: MEMORY EMERGENCY still active (MemAvailable=1.8% below absolute floor) but action cooldown active (31s < 600s, 569s remaining; last trip zone=1) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 01 09:18:02 evo-x2 memory-emergency-guard-check[1273349]: GUARD CHURN-REARM HELD: io PSI some avg60=31.48% is under the 40% bar but the churn units were stopped 31s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 01 09:18:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:18:32 evo-x2 memory-emergency-guard-check[1292473]: GUARD CHURN-REARM HELD: io PSI some avg60=32.89% is under the 40% bar but the churn units were stopped 61s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 01 09:18:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:19:23 evo-x2 memory-emergency-guard-check[1309644]: GUARD CHURN-REARM HELD: io PSI some avg60=37.41% is under the 40% bar but the churn units were stopped 91s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 01 09:19:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:19:02 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 447ms CPU time over 2.629s wall clock time, 5.6M memory peak, 1.4M read from disk, 4K written to disk.
Dec 01 09:19:30 evo-x2 memory-emergency-guard-check[1321999]: GUARD CHURN-REARM HELD: io PSI some avg60=39.91% is under the 40% bar but the churn units were stopped 121s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 01 09:19:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:20:00 evo-x2 memory-emergency-guard-check[1341990]: MEMORY EMERGENCY io drained (io PSI some avg60=39.90% < 40%) — churn units re-armed (re-arm #626)
Dec 01 09:20:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:20:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:21:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:21:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:22:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:22:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:23:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:23:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:24:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:24:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:25:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:25:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:26:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:26:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:27:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:27:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:28:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:28:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:29:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:29:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:30:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:30:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:31:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:31:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:32:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:32:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:33:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:33:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:34:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:34:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:35:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:35:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:36:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:36:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:37:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:37:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:38:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:38:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:39:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:39:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:40:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:40:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:41:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:41:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:42:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:42:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:43:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:43:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:44:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:44:38 evo-x2 memory-emergency-guard-check[2243270]: MEMORY EMERGENCY IO-RESUME: SIGCONTinued 0 paused driver process group(s) — io PSI some avg60=1.13% < 20% sustained 600s
Dec 01 09:44:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:45:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:45:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:46:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:46:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:46:39 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 205ms CPU time over 299ms wall clock time, 6.8M memory peak, 1.2M read from disk, 4K written to disk.
Dec 01 09:47:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:47:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:48:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:48:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:49:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:49:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:50:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:50:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:51:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:51:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:52:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:52:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:53:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:53:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:54:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:54:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:55:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:55:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:56:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:56:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:57:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:57:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:58:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:58:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:59:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 09:59:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:00:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:00:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:01:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:01:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:02:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:02:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:03:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:03:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:04:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:04:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:05:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:05:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:06:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:06:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:07:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:07:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:08:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:08:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:09:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:09:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:10:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:10:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:11:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:11:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:12:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:12:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:13:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:13:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:14:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:14:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:15:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:15:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:16:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:16:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:17:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:17:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:18:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:18:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:19:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:19:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:20:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:20:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:21:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:21:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:22:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:22:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:23:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:23:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:24:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:24:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:25:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:25:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:26:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:26:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:27:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:27:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:28:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:28:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:29:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:29:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:30:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:30:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:31:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:31:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:32:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:32:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:33:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:33:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:34:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:34:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:35:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:35:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:36:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:36:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:37:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:37:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:38:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:38:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:39:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:39:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:40:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:40:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:41:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:41:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:42:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:42:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:43:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:44:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:44:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:45:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:45:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:46:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:46:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:47:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:47:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:48:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:48:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:49:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:49:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:50:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:50:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:51:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:51:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:52:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:52:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:53:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:53:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:54:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:54:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:55:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:55:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:56:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:56:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:57:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:57:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:58:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:58:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:59:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 10:59:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:00:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:00:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:01:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:01:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:02:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:02:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:03:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:03:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:04:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:04:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:05:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:05:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:06:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:06:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:07:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:07:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:08:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:08:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:09:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:09:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:10:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:10:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:11:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:11:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:12:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:12:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:13:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:13:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:14:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:14:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:15:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:15:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:16:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:16:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:17:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:17:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:18:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:18:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:19:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:19:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:20:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:20:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:21:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:21:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:22:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:22:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:23:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:23:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:24:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:24:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:25:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:25:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:26:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:26:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:27:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:27:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:28:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:28:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:29:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:29:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:30:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:30:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:31:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:31:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:32:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:32:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:33:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:33:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:34:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:34:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:35:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:35:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:36:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:36:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:37:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:37:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:38:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:38:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:39:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:39:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:40:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:40:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:41:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:41:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:42:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:42:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:43:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:43:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:44:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:44:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:45:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:45:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:46:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:46:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:47:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:47:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:48:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:48:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:49:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:49:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:50:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:50:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:51:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:51:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:52:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:52:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:53:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:53:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:54:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:54:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:55:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:55:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:56:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:56:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:57:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:57:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:58:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:58:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:59:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 11:59:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:00:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:00:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:01:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:01:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:02:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:02:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:03:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:03:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:04:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:04:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:05:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:05:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:06:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:06:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:07:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:07:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:08:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:08:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:09:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:09:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:10:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:10:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:11:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:11:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:12:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:12:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:13:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:13:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:14:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:14:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:15:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:15:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:16:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:16:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:17:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:17:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:18:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:18:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:19:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:19:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:20:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:20:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:21:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:21:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:22:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:22:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:23:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:23:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:24:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:24:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:25:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:25:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:26:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:26:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:27:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:27:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:28:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:28:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:29:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:29:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:30:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:30:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:31:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:31:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:32:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:32:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:33:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:33:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:34:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:34:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:35:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:35:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:36:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:36:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:37:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:37:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:38:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:38:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:39:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:39:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:40:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:40:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:41:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:42:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:42:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:43:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:43:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:44:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:44:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:45:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:45:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:46:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:46:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:47:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:47:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:48:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:48:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:49:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:49:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:50:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:50:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:51:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:51:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:52:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:52:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:53:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:53:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:54:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:54:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:55:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:55:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:56:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:56:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:57:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:57:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:58:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:58:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:59:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 12:59:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:00:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:00:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:01:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:01:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:02:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:02:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:03:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:03:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:04:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:04:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:05:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:05:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:06:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:06:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:07:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:07:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:08:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:08:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:09:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:09:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:10:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:10:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:11:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:11:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:12:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:12:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:13:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:13:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:14:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:14:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:15:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:15:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:16:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:16:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:17:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:17:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:18:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:18:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:19:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:19:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:20:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:20:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:21:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:21:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:22:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:22:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:23:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:23:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:24:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:24:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:25:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:25:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:26:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:26:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:27:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:27:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:28:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:28:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:29:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:29:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:30:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:30:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:31:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:31:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:32:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:32:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:33:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:33:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:34:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:34:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:35:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:35:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:36:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:36:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:37:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:37:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:38:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:38:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:39:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:39:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:40:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:40:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:41:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:41:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:42:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:42:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:43:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:43:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:44:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:44:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:45:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:45:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:46:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:46:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:47:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:47:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:48:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:48:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:49:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:49:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:50:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:50:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:51:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:51:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:52:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:52:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:53:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:53:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:54:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:54:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:55:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:55:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:56:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:56:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:57:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:57:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:58:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:58:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:59:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 13:59:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:00:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:00:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:01:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:01:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:02:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:02:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:03:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:03:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:04:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:04:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:05:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:05:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:06:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:06:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:07:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:07:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:08:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:08:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:09:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:09:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:10:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:10:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:11:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:11:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:12:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:12:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:13:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:13:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:14:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:14:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:15:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:15:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:16:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:16:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:17:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:17:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:18:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:18:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:19:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:19:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:20:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:20:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:21:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:21:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:22:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:22:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:23:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:24:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:24:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:25:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:25:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:26:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:26:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:27:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:27:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:28:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:28:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:29:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:29:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:30:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:30:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:31:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:31:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:32:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:32:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:33:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:33:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:34:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:34:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:35:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:35:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:36:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:36:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:37:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:37:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:38:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:38:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:39:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:39:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:40:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:40:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:41:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:41:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:42:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:42:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:43:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:43:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:44:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:44:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:45:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:45:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:46:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:46:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:47:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:47:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:48:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:48:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:49:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:49:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:50:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:50:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:51:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:51:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:52:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:52:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:53:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:53:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:54:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:54:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:55:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:55:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:56:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:56:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:57:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:57:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:58:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:59:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 14:59:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:00:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:00:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:01:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:01:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:02:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:02:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:03:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:03:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:04:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:04:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:05:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:05:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:06:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:06:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:07:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:07:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:08:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:08:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:09:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:09:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:10:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:10:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:11:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:11:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:12:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:13:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:13:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:13:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:14:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:14:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:15:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:15:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:16:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:17:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:17:08 evo-x2 memory-emergency-guard-check[2985069]: MEMORY EMERGENCY IO-TOP (trip #13980, zone 6, 3s sample): system.slice @92MB/s [slice], system.slice/overview.service @60MB/s [no pattern], system.slice/system-health-metrics.service @13MB/s [pattern], system.slice/nix-daemon.service @11MB/s [pattern], system.slice/systemd-journald.service @3MB/s [no pattern], user.slice @3MB/s [slice]
Dec 01 15:17:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:17:08 evo-x2 memory-emergency-guard-check[2985069]: MEMORY EMERGENCY IO-PAUSE (trip #13980, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (18 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @92MB/s [slice], system.slice/overview.service @60MB/s [no pattern], system.slice/system-health-metrics.service @13MB/s [pattern], system.slice/nix-daemon.service @11MB/s [pattern], system.slice/systemd-journald.service @3MB/s [no pattern], user.slice @3MB/s [slice])
Dec 01 15:17:08 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.185s CPU time over 4.453s wall clock time, 23.1M memory peak, 4K read from disk, 224K written to disk.
Dec 01 15:17:35 evo-x2 memory-emergency-guard-check[3027408]: MEMORY EMERGENCY still active (I/O PSI some avg60=47.67% sustained (max disk busy 74.3%, MemAvailable=49.6% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 01 15:17:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:18:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:18:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:19:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:19:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:20:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:21:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:22:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:22:29 evo-x2 gatus[103996]: 2026/12/01 15:22:29 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 15:22:29 evo-x2 gatus[103996]: 2026/12/01 15:22:29 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 15:22:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:23:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:23:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:24:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:24:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:26:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:26:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:27:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:27:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:28:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:28:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:29:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:29:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:30:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:30:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:31:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:31:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:32:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:32:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:33:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:33:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:34:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:34:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:35:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:35:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:36:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:37:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:37:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:38:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:38:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:39:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:39:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:40:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:40:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:41:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:41:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:42:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:42:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:43:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:43:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:44:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:44:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:45:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:45:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:46:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:46:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:47:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:47:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:48:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:48:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:49:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:49:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:50:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:51:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:51:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:51:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:52:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:53:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:53:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:53:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:53:56 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 276ms CPU time over 2.397s wall clock time, 4.9M memory peak, 1M read from disk, 4K written to disk.
Dec 01 15:54:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:54:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:55:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:55:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:56:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:56:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:57:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:57:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:58:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:58:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:59:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 15:59:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:00:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:00:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:01:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:01:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:02:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:02:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:03:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:03:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:04:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:04:58 evo-x2 memory-emergency-guard-check[1586278]: MEMORY EMERGENCY IO-TOP (trip #13981, zone 6, 3s sample): user.slice @39MB/s [slice], user.slice/user-1000.slice @39MB/s [slice], user.slice/user-1000.slice/session-1539.scope @17MB/s [pattern], system.slice @14MB/s [slice], user.slice/user-1000.slice/session-686.scope @8MB/s [pattern], system.slice/nix-daemon.service @6MB/s [pattern]
Dec 01 16:04:58 evo-x2 memory-emergency-guard-check[1586278]: IO-PAUSE skip: pgid 1501384 in user.slice/user-1000.slice/session-1539.scope was not I/O-stalled in the trip sample (0 of 7 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Dec 01 16:04:58 evo-x2 memory-emergency-guard-check[1586278]: IO-PAUSE skip: pgid 1501406 in user.slice/user-1000.slice/session-1539.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 01 16:04:58 evo-x2 memory-emergency-guard-check[1586278]: IO-PAUSE skip: pgid 1520512 in user.slice/user-1000.slice/session-1539.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 01 16:04:58 evo-x2 memory-emergency-guard-check[1586278]: IO-PAUSE skip: pgid 1527520 in user.slice/user-1000.slice/session-1539.scope was not I/O-stalled in the trip sample (0 of 7 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Dec 01 16:04:58 evo-x2 memory-emergency-guard-check[1586278]: MEMORY EMERGENCY IO-PAUSE (trip #13981, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (2 matching process group(s) hold a controlling TTY, owner-interactive work is never pausable; movers: user.slice @39MB/s [slice], user.slice/user-1000.slice @39MB/s [slice], user.slice/user-1000.slice/session-1539.scope @17MB/s [pattern], system.slice @14MB/s [slice], user.slice/user-1000.slice/session-686.scope @8MB/s [pattern], system.slice/nix-daemon.service @6MB/s [pattern])
Dec 01 16:04:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:04:58 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.478s CPU time over 4.061s wall clock time, 24.7M memory peak, 296K read from disk, 224K written to disk.
Dec 01 16:05:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:05:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:06:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:06:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:07:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:07:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:08:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:08:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:09:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:09:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:10:26 evo-x2 gatus[103996]: 2026/12/01 16:10:26 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 16:10:26 evo-x2 gatus[103996]: 2026/12/01 16:10:26 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 16:10:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:10:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:11:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:11:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:12:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:12:45 evo-x2 btrfs-gc-admission[1938753]: REFUSE: nix-build-cleanup — memory-emergency-guard tripped 7 min ago (window 60 min).
Dec 01 16:12:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:13:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:13:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:14:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:14:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:15:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:15:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:16:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:16:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:17:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:17:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:18:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:18:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:19:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:19:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:20:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:20:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:21:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:21:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:22:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:22:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:23:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:23:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:24:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:24:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:25:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:25:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:26:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:26:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:27:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:28:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:28:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:29:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:29:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:30:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:30:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:31:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:31:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:32:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:32:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:33:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:33:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:34:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:34:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:35:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:35:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:36:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:36:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:37:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:37:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:38:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:38:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:39:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:39:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:40:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:40:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:41:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:41:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:42:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:43:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:43:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:44:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:44:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:45:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:45:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:46:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:47:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:47:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:48:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:48:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:49:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:49:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:50:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:50:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:51:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:51:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:52:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:52:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:53:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:53:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:54:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:54:11 evo-x2 systemd[1582]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: MEMORY GUARD DEAD" "memory-emergency-guard metrics are missing/stale (-1s old). The automated freeze protection is DOWN. systemctl status memory-emergency-guard".
Dec 01 16:54:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:55:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:55:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:56:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:56:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:57:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:57:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:58:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:58:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:59:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 16:59:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:00:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:00:57 evo-x2 memory-emergency-guard-check[281897]: MEMORY EMERGENCY IO-TOP (trip #13982, zone 6, 3s sample): system.slice @275MB/s [slice], system.slice/forgejo.service @95MB/s [no pattern], user.slice @52MB/s [slice], user.slice/user-1000.slice @52MB/s [slice], system.slice/overview.service @30MB/s [no pattern], system.slice/system-health-metrics.service @28MB/s [pattern]
Dec 01 17:00:57 evo-x2 memory-emergency-guard-check[281897]: MEMORY EMERGENCY IO-PAUSE (trip #13982, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (51 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @275MB/s [slice], system.slice/forgejo.service @95MB/s [no pattern], user.slice @52MB/s [slice], user.slice/user-1000.slice @52MB/s [slice], system.slice/overview.service @30MB/s [no pattern], system.slice/system-health-metrics.service @28MB/s [pattern])
Dec 01 17:00:57 evo-x2 memory-emergency-guard-check[281897]: MEMORY EMERGENCY SEV1 IO-PAUSE DISARMED (trip #13982, zone 6): 3 consecutive zone-6 trips matched NO pausable tree (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — the IO-PAUSE action is structurally disarmed; extend ioPause.cgroupPatterns to the attributed writer
Dec 01 17:00:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:00:56 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.458s CPU time over 7.310s wall clock time, 26.5M memory peak, 692K read from disk, 192K written to disk.
Dec 01 17:01:06 evo-x2 systemd[1582]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: IO-PAUSE DISARMED" "memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 3 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Dec 01 17:01:20 evo-x2 memory-emergency-guard-check[304728]: MEMORY EMERGENCY still active (I/O PSI some avg60=51.79% sustained (max disk busy 99.3%, MemAvailable=19.3% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 01 17:01:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:01:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:02:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:02:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:03:25 evo-x2 memory-emergency-guard-check[416440]: sort: fflush failed: 'standard output': Broken pipe
Dec 01 17:03:25 evo-x2 memory-emergency-guard-check[416440]: sort: write error
Dec 01 17:03:25 evo-x2 memory-emergency-guard-check[410615]: MEMORY EMERGENCY IO-TOP (trip #13983, zone 6, 3s sample): system.slice @138MB/s [slice], system.slice/overview.service @60MB/s [no pattern], user.slice @52MB/s [slice], user.slice/user-1000.slice @48MB/s [slice], user.slice/user-1000.slice/session-536.scope @24MB/s [pattern], system.slice/discordsync.service @16MB/s [no pattern]
Dec 01 17:03:26 evo-x2 memory-emergency-guard-check[410615]: MEMORY EMERGENCY IO-PAUSE (trip #13983, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (42 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @138MB/s [slice], system.slice/overview.service @60MB/s [no pattern], user.slice @52MB/s [slice], user.slice/user-1000.slice @48MB/s [slice], user.slice/user-1000.slice/session-536.scope @24MB/s [pattern], system.slice/discordsync.service @16MB/s [no pattern])
Dec 01 17:03:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:03:26 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.792s CPU time over 6.754s wall clock time, 26.7M memory peak, 72K read from disk, 152K written to disk.
Dec 01 17:04:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:04:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:05:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:05:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:06:04 evo-x2 memory-emergency-guard-check[538264]: MEMORY EMERGENCY IO-TOP (trip #13984, zone 6, 3s sample): system.slice @203MB/s [slice], system.slice/system-health-metrics.service @181MB/s [pattern], user.slice @21MB/s [slice], user.slice/user-1000.slice @17MB/s [slice], system.slice/nix-daemon.service @7MB/s [pattern], user.slice/user-1000.slice/session-26.scope @4MB/s [pattern]
Dec 01 17:06:04 evo-x2 memory-emergency-guard-check[538264]: IO-PAUSE skip: pgid 524768 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (1 of 5 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 01 17:06:49 evo-x2 memory-emergency-guard-check[538264]: MEMORY EMERGENCY IO-PAUSE (trip #13984, zone 6): SIGSTOPped 8 headless driver process group(s) 540195 540196 540205 540213 540220 540221 540227 540231 [drivers: system.slice/system-health-metrics.service(pgid 540195, D 3/5) system.slice/system-health-metrics.service(pgid 540196, D 4/5) system.slice/system-health-metrics.service(pgid 540205, D 4/5) system.slice/system-health-metrics.service(pgid 540213, D 3/5) system.slice/system-health-metrics.service(pgid 540220, D 4/5) system.slice/system-health-metrics.service(pgid 540221, D 4/5) system.slice/system-health-metrics.service(pgid 540227, D 4/5) system.slice/system-health-metrics.service(pgid 540231, D 4/5) ] — sockets stay SERVING; attribution: system.slice +24921MB, system.slice/overview.service +8735MB, user.slice +5808MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s; the pause cap (8 groups) is reached, further drivers stay running until a later trip
Dec 01 17:06:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:06:49 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.564s CPU time over 48.955s wall clock time, 25.1M memory peak, 14.6M read from disk, 320K written to disk.
Dec 01 17:06:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:07:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:07:47 evo-x2 gatus[103996]: 2026/12/01 17:07:47 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 17:07:47 evo-x2 gatus[103996]: 2026/12/01 17:07:47 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 17:07:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:07:57 evo-x2 gatus[103996]: 2026/12/01 17:07:57 [watchdog.handleAlertsToTrigger] Failed to send an alert for endpoint with key=monitoring_memory-emergency-guard: Post "http://localhost:8088/api/ingest": context deadline exceeded (Client.Timeout exceeded while awaiting headers)
Dec 01 17:08:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:08:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:08:59 evo-x2 gatus[103996]: 2026/12/01 17:08:59 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 17:09:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:09:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:10:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:11:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:11:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:12:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:12:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:13:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:13:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:14:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:14:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:15:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:15:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:16:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:17:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:17:47 evo-x2 memory-emergency-guard-check[1105276]: MEMORY EMERGENCY IO-TOP (trip #13985, zone 6, 3s sample): system.slice @274MB/s [slice], system.slice/system-health-metrics.service @122MB/s [pattern], system.slice/mail-relay-verdicts.service @45MB/s [no pattern], system.slice/usb-flap-metrics.service @32MB/s [no pattern], user.slice @26MB/s [slice], system.slice/llama-vlm-cap-idle.service @22MB/s [no pattern]
Dec 01 17:17:47 evo-x2 memory-emergency-guard-check[1105276]: IO-PAUSE skip: pgid 1070039 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 01 17:17:47 evo-x2 memory-emergency-guard-check[1105276]: MEMORY EMERGENCY IO-PAUSE (trip #13985, zone 6): SIGSTOPped 8 headless driver process group(s) 1094335 1094347 1094348 1094350 1094356 1094361 1094365 1094370 [drivers: system.slice/system-health-metrics.service(pgid 1094335, D 3/3) system.slice/system-health-metrics.service(pgid 1094347, D 3/3) system.slice/system-health-metrics.service(pgid 1094348, D 3/3) system.slice/system-health-metrics.service(pgid 1094350, D 3/3) system.slice/system-health-metrics.service(pgid 1094356, D 2/3) system.slice/system-health-metrics.service(pgid 1094361, D 3/3) system.slice/system-health-metrics.service(pgid 1094365, D 3/3) system.slice/system-health-metrics.service(pgid 1094370, D 3/3) ] — sockets stay SERVING; attribution: system.slice +80244MB, user.slice +25404MB, user.slice/user-1000.slice +23608MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s; the pause cap (8 groups) is reached, further drivers stay running until a later trip
Dec 01 17:17:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:17:48 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.981s CPU time over 7.206s wall clock time, 24.7M memory peak, 236K read from disk, 392K written to disk.
Dec 01 17:18:11 evo-x2 memory-emergency-guard-check[1129331]: MEMORY EMERGENCY still active (I/O PSI some avg60=40.02% sustained (max disk busy 97.8%, MemAvailable=18.5% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 01 17:18:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:18:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:19:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:19:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:20:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:20:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:21:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:21:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:22:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:22:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:23:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:23:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:24:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:24:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:25:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:25:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:26:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:26:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:27:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:27:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:28:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:28:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:29:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:29:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:30:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:30:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:31:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:31:45 evo-x2 memory-emergency-guard-check[1829600]: MEMORY EMERGENCY IO-RESUME: SIGCONTinued 0 paused driver process group(s) — io PSI some avg60=2.66% < 20% sustained 600s
Dec 01 17:31:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:32:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:32:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:33:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:33:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:34:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:34:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:35:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:35:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:36:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:36:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:37:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:37:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:38:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:38:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:39:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:39:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:40:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:40:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:41:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:41:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:42:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:42:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:43:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:43:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:44:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:44:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:45:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:45:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:46:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:47:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:47:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:48:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:48:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:49:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:49:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:50:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:50:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:51:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:51:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:52:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:52:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:53:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:53:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:54:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:54:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:55:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:55:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:56:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:56:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:57:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:57:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:58:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:58:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:59:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 17:59:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:00:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:00:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:01:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:01:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:02:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:02:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:03:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:03:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:04:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:04:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:05:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:05:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:06:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:06:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:07:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:07:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:08:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:08:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:09:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:09:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:10:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:10:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:11:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:11:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:12:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:12:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:13:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:13:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:14:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:14:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:15:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:15:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:16:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:16:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:17:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:17:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:18:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:18:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:19:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:19:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:20:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:20:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:21:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:21:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:22:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:22:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:23:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:23:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:24:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:24:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:25:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:25:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:26:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:26:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:27:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:27:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:28:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:28:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:29:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:29:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:30:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:30:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:31:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:31:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:32:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:32:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:33:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:33:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:34:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:34:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:35:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:35:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:36:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:36:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:37:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:37:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:38:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:38:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:39:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:39:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:40:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:40:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:41:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:41:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:42:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:42:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:43:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:43:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:44:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:44:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:45:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:45:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:46:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:46:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:47:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:47:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:48:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:48:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:49:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:49:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:50:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:50:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:51:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:51:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:52:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:52:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:53:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:53:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:54:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:54:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:55:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:55:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:56:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:56:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:57:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:57:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:58:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:58:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:59:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 18:59:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:00:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:00:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:01:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:01:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:02:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:02:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:03:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:03:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:04:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:04:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:05:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:05:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:06:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:06:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:07:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:07:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:08:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:08:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:09:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:09:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:10:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:10:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:11:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:11:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:12:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:12:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:13:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:13:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:14:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:14:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:15:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:15:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:16:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:16:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:17:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:17:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:18:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:18:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:19:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:19:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:20:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:20:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:21:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:21:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:22:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:22:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:23:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:23:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:24:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:24:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:25:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:26:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:26:59 evo-x2 memory-emergency-guard-check[262580]: MEMORY EMERGENCY IO-TOP (trip #13986, zone 6, 3s sample): system.slice @291MB/s [slice], system.slice/system-health-metrics.service @252MB/s [pattern], user.slice/user-1000.slice @33MB/s [slice], user.slice @33MB/s [slice], system.slice/nix-daemon.service @23MB/s [pattern], user.slice/user-1000.slice/user@1000.service @20MB/s [no pattern]
Dec 01 19:26:59 evo-x2 memory-emergency-guard-check[262580]: IO-PAUSE skip: pgid 175506 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (10 groups in this cgroup)
Dec 01 19:26:59 evo-x2 memory-emergency-guard-check[262580]: MEMORY EMERGENCY IO-PAUSE (trip #13986, zone 6): SIGSTOPped 8 headless driver process group(s) 226132 226141 226148 226150 226153 226163 226166 226192 [drivers: system.slice/system-health-metrics.service(pgid 226132, D 4/4) system.slice/system-health-metrics.service(pgid 226141, D 2/4) system.slice/system-health-metrics.service(pgid 226148, D 3/4) system.slice/system-health-metrics.service(pgid 226150, D 4/4) system.slice/system-health-metrics.service(pgid 226153, D 3/4) system.slice/system-health-metrics.service(pgid 226163, D 4/4) system.slice/system-health-metrics.service(pgid 226166, D 4/4) system.slice/system-health-metrics.service(pgid 226192, D 4/4) ] — sockets stay SERVING; attribution: system.slice +688401MB, system.slice/overview.service +487691MB, user.slice +65791MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s; the pause cap (8 groups) is reached, further drivers stay running until a later trip
Dec 01 19:26:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:26:59 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.870s CPU time over 6.140s wall clock time, 22.9M memory peak, 136K read from disk, 344K written to disk.
Dec 01 19:27:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:27:54 evo-x2 memory-emergency-guard-check[343345]: MEMORY EMERGENCY still active (I/O PSI some avg60=44.22% sustained (max disk busy 96.7%, MemAvailable=50.0% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (60s < 150s, 90s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 01 19:27:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:28:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:28:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:29:28 evo-x2 memory-emergency-guard-check[423587]: MEMORY EMERGENCY IO-TOP (trip #13987, zone 6, 3s sample): user.slice @42MB/s [slice], user.slice/user-1000.slice @42MB/s [slice], user.slice/user-1000.slice/session-694.scope @24MB/s [pattern], system.slice @13MB/s [slice], user.slice/user-1000.slice/session-1386.scope @7MB/s [pattern], system.slice/nix-daemon.service @5MB/s [pattern]
Dec 01 19:29:28 evo-x2 memory-emergency-guard-check[423587]: IO-PAUSE skip: pgid 3823893 in user.slice/user-1000.slice/session-694.scope was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Dec 01 19:29:28 evo-x2 memory-emergency-guard-check[423587]: IO-PAUSE skip: pgid 3823920 in user.slice/user-1000.slice/session-694.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 01 19:29:28 evo-x2 memory-emergency-guard-check[423587]: IO-PAUSE skip: pgid 3825906 in user.slice/user-1000.slice/session-694.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 01 19:29:29 evo-x2 memory-emergency-guard-check[423587]: MEMORY EMERGENCY IO-PAUSE (trip #13987, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1796149614), no action this cycle — pressure persists under an already-paused tree (2 matching process group(s) hold a controlling TTY, owner-interactive work is never pausable; movers: user.slice @42MB/s [slice], user.slice/user-1000.slice @42MB/s [slice], user.slice/user-1000.slice/session-694.scope @24MB/s [pattern], system.slice @13MB/s [slice], user.slice/user-1000.slice/session-1386.scope @7MB/s [pattern], system.slice/nix-daemon.service @5MB/s [pattern])
Dec 01 19:29:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:29:29 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.179s CPU time over 5.252s wall clock time, 27.6M memory peak, 120K written to disk.
Dec 01 19:29:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:30:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:30:50 evo-x2 gatus[103996]: 2026/12/01 19:30:50 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 19:30:50 evo-x2 gatus[103996]: 2026/12/01 19:30:50 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 19:30:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:31:00 evo-x2 gatus[103996]: 2026/12/01 19:31:00 [watchdog.handleAlertsToTrigger] Failed to send an alert for endpoint with key=monitoring_memory-emergency-guard: Post "http://localhost:8088/api/ingest": context deadline exceeded (Client.Timeout exceeded while awaiting headers)
Dec 01 19:31:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:31:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:32:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:32:34 evo-x2 gatus[103996]: 2026/12/01 19:32:34 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 19:32:44 evo-x2 gatus[103996]: 2026/12/01 19:32:44 [watchdog.handleAlertsToTrigger] Failed to send an alert for endpoint with key=monitoring_memory-emergency-guard: Post "http://localhost:8088/api/ingest": context deadline exceeded (Client.Timeout exceeded while awaiting headers)
Dec 01 19:32:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:33:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:33:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:34:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:34:31 evo-x2 gatus[103996]: 2026/12/01 19:34:31 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 19:34:41 evo-x2 gatus[103996]: 2026/12/01 19:34:41 [watchdog.handleAlertsToTrigger] Failed to send an alert for endpoint with key=monitoring_memory-emergency-guard: Post "http://localhost:8088/api/ingest": context deadline exceeded (Client.Timeout exceeded while awaiting headers)
Dec 01 19:34:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:35:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:35:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:36:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:36:32 evo-x2 gatus[103996]: 2026/12/01 19:36:32 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 19:36:42 evo-x2 gatus[103996]: 2026/12/01 19:36:42 [watchdog.handleAlertsToTrigger] Failed to send an alert for endpoint with key=monitoring_memory-emergency-guard: Post "http://localhost:8088/api/ingest": context deadline exceeded (Client.Timeout exceeded while awaiting headers)
Dec 01 19:36:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:37:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:37:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:38:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:38:27 evo-x2 gatus[103996]: 2026/12/01 19:38:27 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 19:38:37 evo-x2 gatus[103996]: 2026/12/01 19:38:37 [watchdog.handleAlertsToTrigger] Failed to send an alert for endpoint with key=monitoring_memory-emergency-guard: Post "http://localhost:8088/api/ingest": context deadline exceeded (Client.Timeout exceeded while awaiting headers)
Dec 01 19:38:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:39:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:39:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:40:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:40:26 evo-x2 gatus[103996]: 2026/12/01 19:40:26 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 19:40:27 evo-x2 gatus[103996]: 2026/12/01 19:40:27 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Guard Load-Bearing with description='Memory guard is LOAD-BEARING this boot: memory_emergency_guard_trips_this_boot crossed the per-boot threshold — the guard has repeatedly rescued the boot instead of one bounded event (the 2026-09-28 storm ran 432 trips/boot). Containment is working; the STORM DRIVER is the defect. Check, in order: (1) memory_emergency_guard_trips_this_boot + zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution: journalctl -u memory-emergency-guard --since -4h | grep -E 'IO-TOP [(]trip|top io since'; (3) current PSI/memory regime vs the trip thresholds. Do not restart the guard — find and shed the driver load it keeps stopping.' has been TRIGGERED
Dec 01 19:40:27 evo-x2 gatus[103996]: 2026/12/01 19:40:27 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Load-Bearing with description='Memory guard is LOAD-BEARING this boot: memory_emergency_guard_trips_this_boot crossed the per-boot threshold — the guard has repeatedly rescued the boot instead of one bounded event (the 2026-09-28 storm ran 432 trips/boot). Containment is working; the STORM DRIVER is the defect. Check, in order: (1) memory_emergency_guard_trips_this_boot + zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution: journalctl -u memory-emergency-guard --since -4h | grep -E 'IO-TOP [(]trip|top io since'; (3) current PSI/memory regime vs the trip thresholds. Do not restart the guard — find and shed the driver load it keeps stopping.' has been TRIGGERED
Dec 01 19:40:46 evo-x2 systemnix-deploy-tail[1063857]: ✗ memory-emergency-guard tripped inside the last 60 min (682s ago, read from /var/lib/memory-emergency-guard/last-trip) — episodic IO-storm window (freeze #5 class)
Dec 01 19:40:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:41:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:41:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:42:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:42:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:43:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:43:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:44:30 evo-x2 memory-emergency-guard-check[1233573]: MEMORY EMERGENCY IO-TOP (trip #13988, zone 6, 3s sample): system.slice @88MB/s [slice], system.slice/projects-management-automation.service @43MB/s [no pattern], user.slice @17MB/s [slice], user.slice/user-1000.slice @17MB/s [slice], system.slice/nix-daemon.service @14MB/s [pattern], system.slice/system-systemd\x2dcoredump.slice/systemd-coredump@20-518771-1198922_34743452-0.service @12MB/s [no pattern]
Dec 01 19:44:30 evo-x2 memory-emergency-guard-check[1233573]: MEMORY EMERGENCY IO-PAUSE (trip #13988, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1796149614), no action this cycle — pressure persists under an already-paused tree (31 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @88MB/s [slice], system.slice/projects-management-automation.service @43MB/s [no pattern], user.slice @17MB/s [slice], user.slice/user-1000.slice @17MB/s [slice], system.slice/nix-daemon.service @14MB/s [pattern], system.slice/system-systemd\x2dcoredump.slice/systemd-coredump@20-518771-1198922_34743452-0.service @12MB/s [no pattern])
Dec 01 19:44:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:44:30 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.864s CPU time over 3.828s wall clock time, 34.7M memory peak, 136K read from disk, 240K written to disk.
Dec 01 19:44:57 evo-x2 memory-emergency-guard-check[1273723]: MEMORY EMERGENCY still active (I/O PSI some avg60=40.37% sustained (max disk busy 100.0%, MemAvailable=62.3% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 01 19:44:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:45:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:45:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:46:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:46:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:47:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:47:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:48:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:48:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:49:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:49:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:50:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:50:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:51:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:51:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:52:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:52:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:53:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:53:58 evo-x2 memory-emergency-guard-check[1714472]: MEMORY EMERGENCY io escalation: 3 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 01 19:54:02 evo-x2 memory-emergency-guard-check[1714472]: MEMORY EMERGENCY IO-TOP (trip #13989, zone 6, 3s sample): system.slice @342MB/s [slice], system.slice/mail-relay-verdicts.service @87MB/s [no pattern], system.slice/inboxclean-canary-metrics.service @84MB/s [no pattern], system.slice/signoz-evaluator-deadman.service @84MB/s [no pattern], system.slice/niri-health-metrics.service @78MB/s [no pattern], user.slice @71MB/s [slice]
Dec 01 19:54:02 evo-x2 memory-emergency-guard-check[1714472]: MEMORY EMERGENCY IO-PAUSE (trip #13989, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1796149614), no action this cycle — pressure persists under an already-paused tree (25 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @342MB/s [slice], system.slice/mail-relay-verdicts.service @87MB/s [no pattern], system.slice/inboxclean-canary-metrics.service @84MB/s [no pattern], system.slice/signoz-evaluator-deadman.service @84MB/s [no pattern], system.slice/niri-health-metrics.service @78MB/s [no pattern], user.slice @71MB/s [slice])
Dec 01 19:54:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:54:03 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.573s CPU time over 5.113s wall clock time, 25.7M memory peak, 424K read from disk, 240K written to disk.
Dec 01 19:54:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:54:29 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 299ms CPU time over 1.257s wall clock time, 4.9M memory peak, 1.3M read from disk, 4K written to disk.
Dec 01 19:54:58 evo-x2 memory-emergency-guard-check[1779269]: MEMORY EMERGENCY still active (I/O PSI some avg60=81.37% sustained (max disk busy 99.3%, MemAvailable=51.1% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (60s < 150s, 90s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 01 19:54:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:55:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:55:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:56:29 evo-x2 memory-emergency-guard-check[1839949]: MEMORY EMERGENCY io escalation: 4 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 01 19:56:33 evo-x2 memory-emergency-guard-check[1839949]: MEMORY EMERGENCY IO-TOP (trip #13990, zone 6, 3s sample): system.slice @59MB/s [slice], system.slice/overview.service @40MB/s [no pattern], user.slice @29MB/s [slice], user.slice/user-1000.slice @29MB/s [slice], user.slice/user-1000.slice/user@1000.service @17MB/s [no pattern], user.slice/user-1000.slice/session-673.scope @11MB/s [pattern]
Dec 01 19:56:33 evo-x2 memory-emergency-guard-check[1839949]: MEMORY EMERGENCY IO-PAUSE (trip #13990, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1796149614), no action this cycle — pressure persists under an already-paused tree (22 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @59MB/s [slice], system.slice/overview.service @40MB/s [no pattern], user.slice @29MB/s [slice], user.slice/user-1000.slice @29MB/s [slice], user.slice/user-1000.slice/user@1000.service @17MB/s [no pattern], user.slice/user-1000.slice/session-673.scope @11MB/s [pattern])
Dec 01 19:56:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:56:34 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.420s CPU time over 5.809s wall clock time, 24.7M memory peak, 232K written to disk.
Dec 01 19:56:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:57:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:57:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:58:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:58:59 evo-x2 memory-emergency-guard-check[2039097]: MEMORY EMERGENCY io escalation: 5 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 01 19:59:03 evo-x2 memory-emergency-guard-check[2039097]: MEMORY EMERGENCY IO-TOP (trip #13991, zone 6, 3s sample): user.slice @23MB/s [slice], user.slice/user-1000.slice @23MB/s [slice], user.slice/user-1000.slice/session-1444.scope @14MB/s [pattern], system.slice @13MB/s [slice], user.slice/user-1000.slice/user@1000.service @6MB/s [no pattern], system.slice/nix-daemon.service @4MB/s [pattern]
Dec 01 19:59:03 evo-x2 memory-emergency-guard-check[2039097]: IO-PAUSE skip: pgid 3087263 in user.slice/user-1000.slice/session-1444.scope was not I/O-stalled in the trip sample (0 of 5 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Dec 01 19:59:03 evo-x2 memory-emergency-guard-check[2039097]: IO-PAUSE skip: pgid 3087640 in user.slice/user-1000.slice/session-1444.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 01 19:59:03 evo-x2 memory-emergency-guard-check[2039097]: IO-PAUSE skip: pgid 3131506 in user.slice/user-1000.slice/session-1444.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 01 19:59:03 evo-x2 memory-emergency-guard-check[2039097]: IO-PAUSE skip: pgid 2010765 in user.slice/user-1000.slice/session-1444.scope was not I/O-stalled in the trip sample (0 of 5 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (4 groups in this cgroup)
Dec 01 19:59:03 evo-x2 memory-emergency-guard-check[2039097]: MEMORY EMERGENCY IO-PAUSE (trip #13991, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1796149614), no action this cycle — pressure persists under an already-paused tree (2 matching process group(s) hold a controlling TTY, owner-interactive work is never pausable; movers: user.slice @23MB/s [slice], user.slice/user-1000.slice @23MB/s [slice], user.slice/user-1000.slice/session-1444.scope @14MB/s [pattern], system.slice @13MB/s [slice], user.slice/user-1000.slice/user@1000.service @6MB/s [no pattern], system.slice/nix-daemon.service @4MB/s [pattern])
Dec 01 19:59:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:59:03 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.501s CPU time over 5.517s wall clock time, 24.4M memory peak, 232K written to disk.
Dec 01 19:59:28 evo-x2 memory-emergency-guard-check[2108369]: MEMORY EMERGENCY io drained (io PSI some avg60=33.34% < 40%) — churn units re-armed (re-arm #627)
Dec 01 19:59:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 19:59:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:00:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:00:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:01:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:01:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:02:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:02:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:03:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:03:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:04:26 evo-x2 gatus[103996]: 2026/12/01 20:04:26 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 01 20:04:26 evo-x2 gatus[103996]: 2026/12/01 20:04:26 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 01 20:04:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:04:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:05:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:05:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:06:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:06:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:07:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:08:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:08:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:09:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:09:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:09:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:10:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:11:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:11:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:12:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:12:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:13:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:13:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:14:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:14:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:15:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:15:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:16:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:16:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:17:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:17:30 evo-x2 btrfs-gc-admission[2845255]: REFUSE: nix-build-cleanup — memory-emergency-guard tripped 18 min ago (window 60 min).
Dec 01 20:17:31 evo-x2 memory-emergency-guard-check[2846554]: MEMORY EMERGENCY IO-RESUME: SIGCONTinued 0 paused driver process group(s) — io PSI some avg60=10.76% < 20% sustained 600s
Dec 01 20:17:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:18:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:18:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:19:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:19:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:20:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:20:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:21:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:21:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:22:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:22:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:23:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:23:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:24:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:24:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:25:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:25:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:26:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:26:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:27:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:27:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:28:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:28:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:29:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:29:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:30:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:30:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:31:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:31:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:32:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:32:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:33:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:33:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:34:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:34:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:35:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:35:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:36:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:36:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:37:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:37:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:38:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:38:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:39:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:39:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:40:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:40:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:41:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:41:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:42:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:42:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:43:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:43:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:44:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:44:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:45:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:45:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:46:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:46:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:47:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:47:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:48:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:48:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:49:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:49:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:50:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:50:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:51:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:51:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:52:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:52:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:53:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:53:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:54:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:54:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:55:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:55:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:56:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:56:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:57:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:57:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:58:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:58:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:59:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 20:59:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:00:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:00:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:01:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:01:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:02:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:02:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:03:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:03:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:04:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:04:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:05:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:05:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:06:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:06:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:07:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:07:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:08:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:08:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:09:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:09:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:10:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:10:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:11:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:11:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:12:20 evo-x2 memory-emergency-guard-check[432876]: MEMORY EMERGENCY IO-TOP (trip #13992, zone 6, 3s sample): system.slice @147MB/s [slice], system.slice/overview.service @145MB/s [no pattern], user.slice @11MB/s [slice], user.slice/user-1000.slice @11MB/s [slice], user.slice/user-1000.slice/session-1542.scope @9MB/s [pattern], system.slice/systemd-journald.service @1MB/s [no pattern]
Dec 01 21:12:20 evo-x2 memory-emergency-guard-check[432876]: MEMORY EMERGENCY IO-PAUSE (trip #13992, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (7 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @147MB/s [slice], system.slice/overview.service @145MB/s [no pattern], user.slice @11MB/s [slice], user.slice/user-1000.slice @11MB/s [slice], user.slice/user-1000.slice/session-1542.scope @9MB/s [pattern], system.slice/systemd-journald.service @1MB/s [no pattern])
Dec 01 21:12:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:12:20 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.388s CPU time over 3.477s wall clock time, 26.8M memory peak, 4K read from disk, 160K written to disk.
Dec 01 21:12:47 evo-x2 memory-emergency-guard-check[458191]: MEMORY EMERGENCY still active (I/O PSI some avg60=63.92% sustained (max disk busy 69.5%, MemAvailable=65.2% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 01 21:12:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:13:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:13:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:14:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:14:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:15:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:15:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:16:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:16:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:17:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:17:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:18:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:18:26 evo-x2 gatus[103996]: 2026/12/01 21:18:26 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 21:18:26 evo-x2 gatus[103996]: 2026/12/01 21:18:26 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 01 21:18:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:19:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:19:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:20:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:20:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:21:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:21:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:22:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:22:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:23:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:23:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:24:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:24:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:25:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:25:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:26:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:26:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:27:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:27:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:28:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:28:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:29:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:29:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:30:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:30:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:31:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:32:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:32:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:33:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:33:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:34:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:34:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:35:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:35:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:36:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:36:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:37:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:37:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:38:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:38:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:39:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:39:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:40:01 evo-x2 btrbk-admission[1810482]: REFUSE: btrbk-forgejo — memory-emergency-guard tripped 27 min ago (window 60 min).
Dec 01 21:40:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:40:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:41:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:41:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:42:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:42:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:43:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:43:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:44:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:44:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:45:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:45:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:46:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:46:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:47:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:47:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:48:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:48:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:49:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:49:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:50:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:50:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:51:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:51:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:52:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:52:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:53:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:53:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:54:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:54:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:55:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:55:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:56:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:56:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:57:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:57:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:58:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:58:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:59:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 21:59:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:00:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:00:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:01:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:01:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:02:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:02:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:03:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:03:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:04:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:04:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:05:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:05:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:06:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:06:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:07:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:07:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:08:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:08:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:09:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:09:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:10:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:10:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:11:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:11:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:12:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:12:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:13:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:13:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:14:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:14:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:15:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:15:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:16:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:16:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:17:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:17:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:18:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:18:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:19:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:19:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:20:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:20:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:21:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:21:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:22:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:22:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:23:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:23:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:24:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:24:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:25:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:25:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:26:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:26:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:27:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:27:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:28:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:28:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:29:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:29:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:30:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:30:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:31:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:31:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:32:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:32:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:33:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:33:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:34:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:34:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:35:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:35:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:36:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:36:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:37:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:37:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:38:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:38:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:39:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:39:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:40:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:40:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:41:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:41:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:42:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:42:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:43:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:43:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:44:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:44:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:45:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:45:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:46:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:46:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:47:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:47:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:48:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:48:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:49:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:49:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:50:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:50:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:51:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:51:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:52:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:52:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:53:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:53:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:54:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:54:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:55:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:55:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:56:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:56:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:57:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:57:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:58:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:58:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:59:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 22:59:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:00:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:00:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:01:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:01:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:02:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:02:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:03:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:03:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:04:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:04:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:05:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:05:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:06:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:06:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:07:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:07:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:08:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:08:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:09:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:09:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:10:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:10:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:11:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:11:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:12:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:12:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:13:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:13:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:14:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:14:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:15:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:15:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:16:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:17:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:17:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:18:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:18:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:19:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:19:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:20:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:20:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:21:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:21:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:22:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:22:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:23:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:23:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:24:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:24:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:25:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:25:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:26:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:26:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:27:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:27:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:28:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:28:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:29:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:29:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:30:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:30:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:31:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:31:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:32:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:32:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:33:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:33:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:34:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:34:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:35:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:35:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:36:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:36:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:37:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:37:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:38:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:38:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:39:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:39:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:40:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:40:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:41:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:41:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:42:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:42:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:43:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:43:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:44:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:44:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:45:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:45:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:46:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:46:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:47:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:47:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:48:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:48:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:49:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:49:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:50:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:50:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:51:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:51:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:52:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:52:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:53:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:53:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:54:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:54:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:55:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:55:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:56:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:56:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:57:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:57:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:58:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:58:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:59:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 01 23:59:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:00:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:00:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:01:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:01:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:02:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:02:55 evo-x2 nix-gc-start[147336]: deleting '/nix/store/z8vhs15a6kksxn1mm2k55wxy6lhnd1wm-unit-memory-emergency-guard.service'
Dec 02 00:02:56 evo-x2 nix-gc-start[147336]: deleting '/nix/store/rzlv2870lv1pxm0hgfn6x6iy7nlg983g-unit-memory-emergency-guard.service'
Dec 02 00:02:56 evo-x2 nix-gc-start[147336]: deleting '/nix/store/r5klpr45z4mfqshlsi399km8srpd0pgz-unit-memory-emergency-guard.service.drv'
Dec 02 00:02:56 evo-x2 nix-gc-start[147336]: deleting '/nix/store/qj4z192qmcmwbw34if7mfx1x8rdvs0rc-unit-memory-emergency-guard.service'
Dec 02 00:02:56 evo-x2 nix-gc-start[147336]: deleting '/nix/store/nfqqr9gw22w5r3zsv32hln0zs1p3k0f7-unit-memory-emergency-guard.service'
Dec 02 00:02:56 evo-x2 nix-gc-start[147336]: deleting '/nix/store/mdli62hkd0z1pxxk5mf1p0adf0b8mn2y-unit-memory-emergency-guard.service'
Dec 02 00:02:56 evo-x2 nix-gc-start[147336]: deleting '/nix/store/knfqhcqjz1jpimbbi3impak1v2qcd721-unit-memory-emergency-guard.service'
Dec 02 00:02:56 evo-x2 nix-gc-start[147336]: deleting '/nix/store/kca4ciw3v595l3k0wj5w4i5qjmqp5728-unit-memory-emergency-guard.service'
Dec 02 00:02:56 evo-x2 nix-gc-start[147336]: deleting '/nix/store/k15qzjv24b7gmgr0i2ir2rvd210m747v-unit-memory-emergency-guard.service.drv'
Dec 02 00:02:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/hil4kvf29pjfisi0f4qcf17hy5sq5yim-unit-memory-emergency-guard.service'
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/h1rywk29xhx7yqg33z2k673bahwar9lr-unit-memory-emergency-guard.service.drv'
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/fw5sm9g8dn3dslmjpwlr6pa1ykhnd9vj-unit-memory-emergency-guard.service.drv'
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/fipy30xzn2yp6i6218g7zaagydrkg8ks-unit-memory-emergency-guard.service.drv'
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/cd319dh18b9lhrfd1ig4snqpfqmkp920-unit-memory-emergency-guard.service.drv'
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/bzv6rxj52f6kdyjzpxlbl21y7dm1zzj2-unit-memory-emergency-guard.service.drv'
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/bmzlc105x1kk0mxia25ah0qqaqwhcmgj-unit-memory-emergency-guard.service'
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/bhgsb7ks2mmvs735b9psfvpggzycyfdp-unit-memory-emergency-guard.service.drv'
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/ag7wxysd3vgvynzll1w9wnyscllklslw-unit-memory-emergency-guard.service.drv'
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/7q73q43kv8yxlkrk06vld9s6bmfx2w87-unit-memory-emergency-guard.service'
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/6mcvam2yx2hmzc7qgvrckbnilsd04mi0-unit-memory-emergency-guard.service.drv'
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/3mmh150fd95kgbcfk7j3z54c0bnddk73-unit-memory-emergency-guard.service.drv'
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/1f07pvn7ynd2v733jslyy1hkh9h1aydv-unit-memory-emergency-guard.service'
Dec 02 00:02:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/19ppv6a8qxx22hycb4dn0afghlxxvlna-unit-memory-emergency-guard.service.drv'
Dec 02 00:03:16 evo-x2 nix-gc-start[147336]: deleting '/nix/store/wsn4hai0ygh2jmb3qd1jdfd0ypwdd50i-memory-emergency-guard-check'
Dec 02 00:03:16 evo-x2 nix-gc-start[147336]: deleting '/nix/store/p627advlp1cqia9g54zqvq2m016gklw4-memory-emergency-guard-check'
Dec 02 00:03:16 evo-x2 nix-gc-start[147336]: deleting '/nix/store/jgcjw51kpvdqis01x0cz31qldchpic15-memory-emergency-guard-check.drv'
Dec 02 00:03:16 evo-x2 nix-gc-start[147336]: deleting '/nix/store/gj3ba4dc07kfp7l28njvgwxmxv2h5i02-memory-emergency-guard-check.drv'
Dec 02 00:03:16 evo-x2 nix-gc-start[147336]: deleting '/nix/store/1x6y2lyrzmri5nnsmf343g0klps5mpqx-memory-emergency-guard-check'
Dec 02 00:03:16 evo-x2 nix-gc-start[147336]: deleting '/nix/store/1bf7lqhrbfhhsgjjyv7m7191m4hnxnlg-memory-emergency-guard-check.drv'
Dec 02 00:03:23 evo-x2 nix-gc-start[147336]: deleting '/nix/store/wv44qfd94y51cjqsxyqaxplj0f2khscc-unit-memory-emergency-guard.timer.drv'
Dec 02 00:03:23 evo-x2 nix-gc-start[147336]: deleting '/nix/store/qyagpdsbvilvffyij3wcw35cmz9slcdd-unit-memory-emergency-guard.timer'
Dec 02 00:03:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:03:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:03:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/z2c5llmjg7cdy4q8x9xq8240626yd6vz-memory-emergency-guard-check'
Dec 02 00:03:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/qrxw2kqixsnsanc67nwbcaqjdwg9hzjz-memory-emergency-guard-check'
Dec 02 00:03:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/hf2izp5id826x4babpqcpdhjqwbzjhnv-memory-emergency-guard-check'
Dec 02 00:03:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/f0fps5zs7avixq4bg7k5jiqgxvq6s36k-memory-emergency-guard-check'
Dec 02 00:03:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/bgai63qh1macfw1215wlckcypkw1c1wb-memory-emergency-guard-check'
Dec 02 00:03:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/b87z7izw97ms64dxhp53kakjhq27j6q5-memory-emergency-guard-check'
Dec 02 00:03:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/20ig4chjq99ci4qm8imbwksgajlc2g0i-memory-emergency-guard-check.drv'
Dec 02 00:03:57 evo-x2 nix-gc-start[147336]: deleting '/nix/store/19qlmz64n4j9306gyi2f3gwqaka63pqq-memory-emergency-guard-check'
Dec 02 00:04:10 evo-x2 nix-gc-start[147336]: deleting '/nix/store/s21nl27yzxmashhxfpbhxcij8x5kjsnq-memory-emergency-guard-check.drv'
Dec 02 00:04:10 evo-x2 nix-gc-start[147336]: deleting '/nix/store/rpfy8kb8vymcrkf17gvsy55jr6shkzw7-memory-emergency-guard-check.drv'
Dec 02 00:04:10 evo-x2 nix-gc-start[147336]: deleting '/nix/store/nbnv6fc0ii4c5dgr23b9lfy4syc1fvsa-memory-emergency-guard-check.drv'
Dec 02 00:04:10 evo-x2 nix-gc-start[147336]: deleting '/nix/store/jf4ajvi6nfdnadvaasixlsp8g718mfpi-memory-emergency-guard-check.drv'
Dec 02 00:04:10 evo-x2 nix-gc-start[147336]: deleting '/nix/store/f2awrg4b6ivc8nc07ikrqz7ps1k5dr0m-memory-emergency-guard-check.drv'
Dec 02 00:04:10 evo-x2 nix-gc-start[147336]: deleting '/nix/store/bq5qq55wvl821ncjsjg3m84mz5k86mkn-memory-emergency-guard-check.drv'
Dec 02 00:04:10 evo-x2 nix-gc-start[147336]: deleting '/nix/store/6d2iigqnpca5gc5hb7mp4gcn0zmk21q9-memory-emergency-guard-check.drv'
Dec 02 00:04:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:04:36 evo-x2 nix-gc-start[147336]: deleting '/nix/store/zpad1lw9yc2w2jarmz88s2448jhj3h6d-unit-memory-emergency-guard.service'
Dec 02 00:04:36 evo-x2 nix-gc-start[147336]: deleting '/nix/store/sjap4ag56r42mn6mf3m4rnk8dppya6fj-unit-memory-emergency-guard.service'
Dec 02 00:04:36 evo-x2 nix-gc-start[147336]: deleting '/nix/store/ppbp7nxmq18yhwydfjpcri0qd8cqxjcx-unit-memory-emergency-guard.service'
Dec 02 00:04:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:05:07 evo-x2 nix-gc-start[147336]: deleting '/nix/store/zn5pr944kv55shah3517cj0phmlgy3mp-unit-memory-emergency-guard.service.drv'
Dec 02 00:05:07 evo-x2 nix-gc-start[147336]: deleting '/nix/store/p6spgcbxvmwzjz879q00yym7j5p6ncxv-unit-memory-emergency-guard.service.drv'
Dec 02 00:05:07 evo-x2 nix-gc-start[147336]: deleting '/nix/store/zqvnpxgjgmcxfyzrk1vg55nwi2syycj2-memory-emergency-guard-check.drv'
Dec 02 00:05:07 evo-x2 nix-gc-start[147336]: deleting '/nix/store/lsqbcsj9mx2axlx2y80mn2bdd8l6hyvg-memory-emergency-guard-check'
Dec 02 00:05:07 evo-x2 nix-gc-start[147336]: deleting '/nix/store/grriignhxdmg5grzyb6i5snz2h1xfwy4-memory-emergency-guard-check.drv'
Dec 02 00:05:07 evo-x2 nix-gc-start[147336]: deleting '/nix/store/94qhj9dh0l1narnr9prs4fhfxl4s1dzi-memory-emergency-guard-check'
Dec 02 00:05:07 evo-x2 nix-gc-start[147336]: deleting '/nix/store/66hca3qxfaybx8688yra76amqhspnp09-unit-memory-emergency-guard.service.drv'
Dec 02 00:05:07 evo-x2 nix-gc-start[147336]: deleting '/nix/store/mmqrydq9a56g2la2m8l8ic25fcka5c1r-memory-emergency-guard-check.drv'
Dec 02 00:05:07 evo-x2 nix-gc-start[147336]: deleting '/nix/store/31mhfn0qcpr4la9qhwvcym8h39x4z1q3-memory-emergency-guard-check'
Dec 02 00:05:12 evo-x2 nix-gc-start[147336]: deleting '/nix/store/sc5kpj3v76h9x2g9xxw57k6nxdm7f06q-unit-memory-emergency-guard.timer.drv'
Dec 02 00:05:12 evo-x2 nix-gc-start[147336]: deleting '/nix/store/7294l83mcf94h1rfkkp77rk2y6a4yi78-unit-memory-emergency-guard.timer'
Dec 02 00:05:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:05:53 evo-x2 nix-gc-start[147336]: deleting '/nix/store/6wa8yrkxb77811f8nksrzy41dxwip05b-unit-memory-emergency-guard.service.drv'
Dec 02 00:05:53 evo-x2 nix-gc-start[147336]: deleting '/nix/store/r5w0aivzchpdan684dx4pidllrf0z29d-memory-emergency-guard-check.drv'
Dec 02 00:05:53 evo-x2 nix-gc-start[147336]: deleting '/nix/store/64y87il2l8imk3c8jflncbnwyhb45n57-unit-memory-emergency-guard.service'
Dec 02 00:05:53 evo-x2 nix-gc-start[147336]: deleting '/nix/store/940r1jzkfkwgbb6kahj0c0jz6fi13xfx-memory-emergency-guard-check'
Dec 02 00:05:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:06:08 evo-x2 nix-gc-start[147336]: deleting '/nix/store/j83mqgkj5lp677rqg0gylz59xicdgfhy-unit-memory-emergency-guard.service'
Dec 02 00:06:08 evo-x2 nix-gc-start[147336]: deleting '/nix/store/i3vg4hqmcjpjnv6a2g5r6isa4p5srpww-memory-emergency-guard-check'
Dec 02 00:06:08 evo-x2 nix-gc-start[147336]: deleting '/nix/store/d4k224ah9pn2dk91w76kzq6641frp0av-unit-memory-emergency-guard.service.drv'
Dec 02 00:06:08 evo-x2 nix-gc-start[147336]: deleting '/nix/store/nd71gwaww4y2c2q09kb6gw1ajmmwhnvl-memory-emergency-guard-check.drv'
Dec 02 00:06:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:06:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:07:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:07:40 evo-x2 nix-gc-start[147336]: deleting '/nix/store/al27w7ny5b19h2xy22hxxfpgbwp03kk4-unit-memory-emergency-guard.service.drv'
Dec 02 00:07:46 evo-x2 nix-gc-start[147336]: deleting '/nix/store/4ra5ynlxsw21axjbqadv9abwb1fa7lyk-memory-emergency-guard-check.drv'
Dec 02 00:07:49 evo-x2 nix-gc-start[147336]: deleting '/nix/store/3a60aixrf1lxi7k2krnp6g66n5la6xbi-unit-memory-emergency-guard.service.drv'
Dec 02 00:07:49 evo-x2 nix-gc-start[147336]: deleting '/nix/store/jh5nfa6v46c566cdxkqyf4i3lczpz683-memory-emergency-guard-check.drv'
Dec 02 00:07:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:08:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:08:33 evo-x2 nix-gc-start[147336]: deleting '/nix/store/xmiic5yar0rl29hb7cyzmmvngnh8xbyj-memory-emergency-guard-host-shape-build.drv'
Dec 02 00:08:33 evo-x2 nix-gc-start[147336]: deleting '/nix/store/ffw209ysziarxplsw2cmj6p9v25vpwav-memory-emergency-guard-host-shape-build'
Dec 02 00:08:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:09:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:09:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:10:23 evo-x2 nix-gc-start[147336]: deleting '/nix/store/zn7q528nsr5yacr99fjghjk5q7i7dwyl-memory-emergency-guard.nix'
Dec 02 00:10:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:10:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:11:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:11:33 evo-x2 nix-gc-start[147336]: deleting '/nix/store/nz8n4flyrq9051pc7mlp07ldbsm0h719-vm-test-run-memory-emergency-guard.drv'
Dec 02 00:11:33 evo-x2 nix-gc-start[147336]: deleting '/nix/store/lg7g588jfvl0g07cs3sm8w58blc7vhs6-nixos-test-driver-memory-emergency-guard.drv'
Dec 02 00:11:33 evo-x2 nix-gc-start[147336]: deleting '/nix/store/f00hniwbiifywj05v0hbq5dc6cvsfrpp-memory-emergency-guard-host-shape-build.drv'
Dec 02 00:11:33 evo-x2 nix-gc-start[147336]: deleting '/nix/store/bd850znbfq6ax44rq89s86nfrl11p0mw-unit-memory-emergency-guard.service.drv'
Dec 02 00:11:33 evo-x2 nix-gc-start[147336]: deleting '/nix/store/gb4m2ff8gn7viib9n473xymb6l2975ji-memory-emergency-guard-check.drv'
Dec 02 00:11:33 evo-x2 nix-gc-start[147336]: deleting '/nix/store/0md0qbjb8xp560myg6gd9j4sm6ylw9ns-unit-memory-emergency-guard.service.drv'
Dec 02 00:11:33 evo-x2 nix-gc-start[147336]: deleting '/nix/store/k6fg53jxshrgbpv9cs5j1n05gywz7bxl-memory-emergency-guard-check.drv'
Dec 02 00:11:48 evo-x2 nix-gc-start[147336]: deleting '/nix/store/k2gfh31nr2i4ndm6vnshjhxb6igi7491-unit-memory-emergency-guard.timer.drv'
Dec 02 00:11:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:12:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:12:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:13:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:13:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:14:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:14:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:15:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:15:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:16:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:16:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:17:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:17:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:18:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:18:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:19:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:19:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:20:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:20:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:21:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:21:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:22:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:22:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:23:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:23:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:24:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:24:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:25:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:25:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:26:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:26:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:27:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:27:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:28:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:28:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:29:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:29:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:30:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:30:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:31:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:31:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:32:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:32:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:33:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:33:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:34:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:34:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:35:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:35:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:36:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:36:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:37:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:38:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:38:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:39:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:39:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:40:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:40:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:41:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:41:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:42:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:42:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:43:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:43:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:44:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:44:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:45:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:45:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:46:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:46:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:47:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:47:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:48:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:48:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:49:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:49:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:50:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:50:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:51:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:51:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:52:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:52:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:53:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:53:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:54:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:54:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:55:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:55:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:56:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:56:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:57:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:57:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:58:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:58:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:59:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 00:59:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:00:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:00:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:01:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:01:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:02:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:02:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:03:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:03:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:04:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:04:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:05:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:05:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:06:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:06:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:07:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:07:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:08:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:08:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:09:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:09:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:10:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:10:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:11:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:11:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:12:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:12:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:13:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:13:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:14:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:14:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:15:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:15:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:16:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:16:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:17:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:17:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:18:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:18:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:19:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:19:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:20:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:20:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:21:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:21:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:22:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:22:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:23:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:23:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:24:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:24:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:25:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:25:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:26:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:26:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:27:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:27:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:28:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:28:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:29:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:29:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:30:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:30:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:31:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:31:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:32:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:32:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:33:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:33:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:34:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:34:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:35:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:35:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:36:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:36:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:37:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:37:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:38:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:38:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:39:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:39:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:40:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:40:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:41:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:41:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:42:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:42:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:43:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:43:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:44:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:44:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:45:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:45:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:46:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:46:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:47:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:47:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:48:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:48:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:49:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:49:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:50:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:50:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:51:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:51:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:52:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:52:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:53:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:53:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:54:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:54:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:55:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:55:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:56:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:56:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:57:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:57:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:58:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:58:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:59:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 01:59:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:00:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:00:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:01:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:01:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:02:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:02:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:03:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:03:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:04:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:04:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:05:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:05:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:06:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:06:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:07:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:07:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:08:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:08:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:09:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:09:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:10:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:10:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:11:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:11:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:12:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:12:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:13:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:13:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:14:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:14:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:15:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:15:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:16:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:16:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:17:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:17:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:18:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:18:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:19:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:19:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:20:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:20:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:21:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:21:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:22:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:22:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:23:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:23:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:24:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:24:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:25:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:25:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:26:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:26:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:27:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:27:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:28:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:28:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:29:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:29:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:30:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:30:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:31:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:31:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:32:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:32:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:33:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:33:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:34:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:34:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:35:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:35:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:36:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:36:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:37:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:37:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:38:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:38:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:39:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:39:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:40:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:40:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:41:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:41:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:42:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:42:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:43:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:43:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:44:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:44:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:45:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:45:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:46:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:46:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:47:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:47:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:48:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:48:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:49:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:49:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:50:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:50:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:51:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:51:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:52:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:52:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:53:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:53:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:54:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:54:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:55:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:55:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:56:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:56:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:57:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:57:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:58:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:58:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:59:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 02:59:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:00:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:00:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:01:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:01:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:02:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:02:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:03:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:03:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:04:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:04:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:05:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:05:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:06:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:06:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:07:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:07:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:08:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:08:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:09:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:09:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:10:16 evo-x2 memory-emergency-guard-check[3453334]: MEMORY EMERGENCY IO-TOP (trip #13993, zone 6, 3s sample): system.slice @282MB/s [slice], system.slice/clickhouse.service @270MB/s [no pattern], system.slice/run-p3453664-i45392689.service @11MB/s [no pattern], system.slice/gatus.service @1MB/s [no pattern], system.slice/overview.service @0MB/s [no pattern], user.slice/user-1000.slice/user@1000.service @0MB/s [no pattern]
Dec 02 03:10:16 evo-x2 memory-emergency-guard-check[3453334]: MEMORY EMERGENCY IO-PAUSE (trip #13993, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (no pattern covers any driver; movers: system.slice @282MB/s [slice], system.slice/clickhouse.service @270MB/s [no pattern], system.slice/run-p3453664-i45392689.service @11MB/s [no pattern], system.slice/gatus.service @1MB/s [no pattern], system.slice/overview.service @0MB/s [no pattern], user.slice/user-1000.slice/user@1000.service @0MB/s [no pattern])
Dec 02 03:10:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:10:16 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.398s CPU time over 3.494s wall clock time, 20.5M memory peak, 52K read from disk, 224K written to disk.
Dec 02 03:10:42 evo-x2 memory-emergency-guard-check[3468767]: MEMORY EMERGENCY still active (I/O PSI some avg60=47.64% sustained (max disk busy 98.0%, MemAvailable=65.9% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 03:10:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:11:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:11:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:12:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:12:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:13:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:13:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:14:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:14:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:15:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:15:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:16:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:16:26 evo-x2 gatus[103996]: 2026/12/02 03:16:26 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 02 03:16:26 evo-x2 gatus[103996]: 2026/12/02 03:16:26 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 02 03:16:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:17:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:17:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:18:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:18:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:19:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:19:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:20:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:20:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:21:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:21:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:22:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:22:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:23:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:23:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:24:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:24:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:25:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:25:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:26:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:26:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:27:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:27:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:28:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:28:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:29:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:29:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:30:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:30:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:31:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:31:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:32:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:32:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:33:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:33:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:34:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:34:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:35:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:35:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:36:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:36:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:37:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:37:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:38:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:38:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:39:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:39:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:40:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:40:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:41:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:41:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:42:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:42:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:43:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:43:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:44:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:44:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:45:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:45:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:46:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:46:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:47:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:47:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:48:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:48:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:49:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:49:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:50:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:50:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:51:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:51:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:52:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:52:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:53:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:53:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:54:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:54:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:55:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:55:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:56:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:56:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:57:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:57:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:58:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:58:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:59:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 03:59:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:00:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:00:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:01:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:01:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:02:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:02:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:03:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:03:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:04:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:04:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:05:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:05:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:06:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:06:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:07:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:07:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:08:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:08:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:09:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:09:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:10:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:10:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:11:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:11:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:12:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:12:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:13:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:13:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:14:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:15:02 evo-x2 memory-emergency-guard-check[537767]: MEMORY EMERGENCY IO-TOP (trip #13994, zone 6, 3s sample): system.slice @32MB/s [slice], system.slice/cv-server.service @11MB/s [no pattern], system.slice/llama-chat.service @11MB/s [pattern], system.slice/hermes.service @3MB/s [no pattern], system.slice/system-immich.slice/immich-server.service @2MB/s [no pattern], system.slice/system-immich.slice @2MB/s [slice]
Dec 02 04:15:02 evo-x2 memory-emergency-guard-check[537767]: IO-PAUSE skip: pgid 381369 in system.slice/llama-chat.service was not I/O-stalled in the trip sample (0 of 10 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (2 groups in this cgroup)
Dec 02 04:15:02 evo-x2 memory-emergency-guard-check[537767]: MEMORY EMERGENCY IO-PAUSE (trip #13994, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (1 headless process group(s) beside other groups were not I/O-stalled in the trip sample (10 passes, bar 3): bystanders are never pausable; movers: system.slice @32MB/s [slice], system.slice/cv-server.service @11MB/s [no pattern], system.slice/llama-chat.service @11MB/s [pattern], system.slice/hermes.service @3MB/s [no pattern], system.slice/system-immich.slice/immich-server.service @2MB/s [no pattern], system.slice/system-immich.slice @2MB/s [slice])
Dec 02 04:15:02 evo-x2 memory-emergency-guard-check[537767]: MEMORY EMERGENCY SEV1 IO-PAUSE DISARMED (trip #13994, zone 6): 3 consecutive zone-6 trips matched NO pausable tree (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — the IO-PAUSE action is structurally disarmed; extend ioPause.cgroupPatterns to the attributed writer
Dec 02 04:15:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:15:02 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.727s CPU time over 3.547s wall clock time, 27.8M memory peak, 100K read from disk, 160K written to disk.
Dec 02 04:15:07 evo-x2 systemd[1582]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: IO-PAUSE DISARMED" "memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 3 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Dec 02 04:15:29 evo-x2 memory-emergency-guard-check[561568]: MEMORY EMERGENCY still active (I/O PSI some avg60=42.67% sustained (max disk busy 100.0%, MemAvailable=49.2% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 04:15:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:15:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:16:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:16:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:17:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:17:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:18:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:18:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:19:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:19:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:20:26 evo-x2 gatus[103996]: 2026/12/02 04:20:26 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 02 04:20:26 evo-x2 gatus[103996]: 2026/12/02 04:20:26 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 02 04:20:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:20:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:21:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:21:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:22:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:22:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:23:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:23:43 evo-x2 btrfs-gc-admission[871733]: REFUSE: nix-build-cleanup — memory-emergency-guard tripped 8 min ago (window 60 min).
Dec 02 04:23:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:24:17 evo-x2 btrfs-gc-admission[879482]: REFUSE: btrfs-compsize — memory-emergency-guard tripped 9 min ago (window 60 min).
Dec 02 04:24:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:24:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:25:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:25:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:26:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:27:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:27:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:28:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:28:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:29:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:29:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:30:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:30:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:31:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:31:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:32:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:32:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:33:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:33:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:34:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:34:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:35:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:35:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:36:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:36:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:37:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:37:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:38:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:38:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:39:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:39:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:40:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:40:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:41:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:41:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:42:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:42:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:43:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:43:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:44:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:44:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:45:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:45:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:46:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:46:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:47:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:47:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:48:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:48:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:48:36 evo-x2 gatus[103996]: 2026/12/02 04:48:36 [watchdog.handleAlertsToResolve] Failed to send an alert for endpoint with key=monitoring_memory-emergency-guard: Post "http://localhost:8088/api/ingest": context deadline exceeded (Client.Timeout exceeded while awaiting headers)
Dec 02 04:49:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:49:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:50:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:50:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:51:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:51:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:52:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:52:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:53:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:53:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:54:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:54:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:55:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:55:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:56:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:56:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:57:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:57:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:58:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:58:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:59:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 04:59:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:00:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:00:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:01:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:01:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:02:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:02:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:03:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:03:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:04:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:04:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:05:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:05:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:06:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:06:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:07:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:07:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:08:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:08:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:09:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:09:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:10:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:10:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:11:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:11:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:12:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:12:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:13:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:13:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:14:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:14:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:15:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:15:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:16:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:16:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:17:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:17:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:18:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:18:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:19:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:19:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:20:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:20:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:21:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:21:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:22:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:22:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:23:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:23:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:24:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:24:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:25:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:25:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:26:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:26:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:27:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:27:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:28:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:28:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:29:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:29:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:30:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:30:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:31:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:31:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:32:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:32:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:33:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:33:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:34:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:35:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:35:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:36:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:36:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:37:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:37:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:38:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:38:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:39:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:39:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:40:04 evo-x2 memory-emergency-guard-check[763275]: MEMORY EMERGENCY IO-TOP (trip #13995, zone 6, 3s sample): system.slice @421MB/s [slice], system.slice/llama-chat.service @170MB/s [pattern], user.slice @93MB/s [slice], user.slice/user-1000.slice @92MB/s [slice], system.slice/tq-agent-pool.service @64MB/s [pattern], system.slice/overview.service @54MB/s [no pattern]
Dec 02 05:40:04 evo-x2 memory-emergency-guard-check[763275]: IO-PAUSE skip: pgid 725162 in system.slice/llama-chat.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (2 groups in this cgroup)
Dec 02 05:40:04 evo-x2 memory-emergency-guard-check[763275]: MEMORY EMERGENCY IO-PAUSE (trip #13995, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (1 headless process group(s) beside other groups were not I/O-stalled in the trip sample (8 passes, bar 2): bystanders are never pausable; movers: system.slice @421MB/s [slice], system.slice/llama-chat.service @170MB/s [pattern], user.slice @93MB/s [slice], user.slice/user-1000.slice @92MB/s [slice], system.slice/tq-agent-pool.service @64MB/s [pattern], system.slice/overview.service @54MB/s [no pattern])
Dec 02 05:40:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:40:04 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.285s CPU time over 4.047s wall clock time, 23.2M memory peak, 1012K read from disk, 228K written to disk.
Dec 02 05:40:31 evo-x2 memory-emergency-guard-check[797982]: MEMORY EMERGENCY still active (I/O PSI some avg60=59.58% sustained (max disk busy 88.3%, MemAvailable=29.3% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 05:40:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:41:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:41:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:42:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:42:35 evo-x2 memory-emergency-guard-check[889607]: MEMORY EMERGENCY IO-TOP (trip #13996, zone 6, 3s sample): system.slice @393MB/s [slice], system.slice/llama-chat.service @101MB/s [pattern], system.slice/tq-agent-pool.service @77MB/s [pattern], system.slice/overview.service @44MB/s [no pattern], system.slice/niri-health-metrics.service @37MB/s [no pattern], system.slice/inboxclean-canary-metrics.service @31MB/s [no pattern]
Dec 02 05:42:35 evo-x2 memory-emergency-guard-check[889607]: IO-PAUSE skip: pgid 725162 in system.slice/llama-chat.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (2 groups in this cgroup)
Dec 02 05:42:35 evo-x2 memory-emergency-guard-check[889607]: MEMORY EMERGENCY IO-PAUSE (trip #13996, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (1 headless process group(s) beside other groups were not I/O-stalled in the trip sample (4 passes, bar 1): bystanders are never pausable; movers: system.slice @393MB/s [slice], system.slice/llama-chat.service @101MB/s [pattern], system.slice/tq-agent-pool.service @77MB/s [pattern], system.slice/overview.service @44MB/s [no pattern], system.slice/niri-health-metrics.service @37MB/s [no pattern], system.slice/inboxclean-canary-metrics.service @31MB/s [no pattern])
Dec 02 05:42:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:42:36 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.909s CPU time over 5.817s wall clock time, 21.5M memory peak, 312K read from disk, 216K written to disk.
Dec 02 05:43:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:43:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:44:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:44:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:45:04 evo-x2 memory-emergency-guard-check[1024866]: MEMORY EMERGENCY IO-TOP (trip #13997, zone 6, 3s sample): system.slice @250MB/s [slice], system.slice/overview.service @66MB/s [no pattern], system.slice/tq-agent-pool.service @61MB/s [pattern], system.slice/nix-daemon.service @40MB/s [pattern], user.slice @13MB/s [slice], user.slice/user-1000.slice @12MB/s [slice]
Dec 02 05:45:04 evo-x2 memory-emergency-guard-check[1024866]: MEMORY EMERGENCY IO-PAUSE (trip #13997, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (23 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @250MB/s [slice], system.slice/overview.service @66MB/s [no pattern], system.slice/tq-agent-pool.service @61MB/s [pattern], system.slice/nix-daemon.service @40MB/s [pattern], user.slice @13MB/s [slice], user.slice/user-1000.slice @12MB/s [slice])
Dec 02 05:45:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:45:05 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.224s CPU time over 4.575s wall clock time, 21.8M memory peak, 216K written to disk.
Dec 02 05:45:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:46:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:46:29 evo-x2 gatus[103996]: 2026/12/02 05:46:29 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 02 05:46:30 evo-x2 gatus[103996]: 2026/12/02 05:46:29 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 02 05:46:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:47:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:47:36 evo-x2 memory-emergency-guard-check[1144576]: MEMORY EMERGENCY IO-TOP (trip #13998, zone 6, 3s sample): system.slice @462MB/s [slice], system.slice/system-health-metrics.service @148MB/s [pattern], system.slice/overview.service @78MB/s [no pattern], system.slice/tq-agent-pool.service @70MB/s [pattern], system.slice/restic-backups-app-dumps.service @51MB/s [no pattern], system.slice/papdashboard.service @49MB/s [no pattern]
Dec 02 05:47:37 evo-x2 memory-emergency-guard-check[1144576]: IO-PAUSE skip: pgid 1102297 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (9 groups in this cgroup)
Dec 02 05:47:37 evo-x2 memory-emergency-guard-check[1144576]: MEMORY EMERGENCY IO-PAUSE (trip #13998, zone 6): SIGSTOPped 8 headless driver process group(s) 1108811 1108816 1108817 1108823 1108826 1108832 1108844 1108891 [drivers: system.slice/system-health-metrics.service(pgid 1108811, D 3/4) system.slice/system-health-metrics.service(pgid 1108816, D 4/4) system.slice/system-health-metrics.service(pgid 1108817, D 2/4) system.slice/system-health-metrics.service(pgid 1108823, D 2/4) system.slice/system-health-metrics.service(pgid 1108826, D 3/4) system.slice/system-health-metrics.service(pgid 1108832, D 2/4) system.slice/system-health-metrics.service(pgid 1108844, D 3/4) system.slice/system-health-metrics.service(pgid 1108891, D 3/4) ] — sockets stay SERVING; attribution: system.slice +41456MB, system.slice/nix-daemon.service +7635MB, system.slice/overview.service +7509MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s; the pause cap (8 groups) is reached, further drivers stay running until a later trip
Dec 02 05:47:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:47:37 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.942s CPU time over 6.766s wall clock time, 21.4M memory peak, 100K read from disk, 384K written to disk.
Dec 02 05:48:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:48:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:49:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:49:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:50:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:50:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:51:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:51:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:53:40 evo-x2 gatus[103996]: 2026/12/02 05:53:40 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Guard Backup Starved with description='Nightly btrbk pool receives have been guard-stopped for >6h — backups are starving behind a sustained IO storm (2026-09-26..28: three missed nights). Check: journalctl -u memory-emergency-guard --since -1h | grep -E 'catch-up|re-arm'; ls /mnt/pool/backups/root/. If no catch-up slot is granting, io PSI never drained under the resume bar — a manual quiet-window 'sudo systemctl start btrbk-root.service' closes the gap.' has been TRIGGERED
Dec 02 05:53:40 evo-x2 gatus[103996]: 2026/12/02 05:53:40 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Backup Starved with description='Nightly btrbk pool receives have been guard-stopped for >6h — backups are starving behind a sustained IO storm (2026-09-26..28: three missed nights). Check: journalctl -u memory-emergency-guard --since -1h | grep -E 'catch-up|re-arm'; ls /mnt/pool/backups/root/. If no catch-up slot is granting, io PSI never drained under the resume bar — a manual quiet-window 'sudo systemctl start btrbk-root.service' closes the gap.' has been TRIGGERED
Dec 02 05:53:40 evo-x2 gatus[103996]: 2026/12/02 05:53:40 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Guard PSI Episodes with description='Memory guard PSI episode bucket is at/above HALF its Zone-5 trip count — episodic avg10 stall episodes are accumulating toward an emergency trip (the 2026-08-31 pre-freeze signature: recurring spikes while avg60 stayed low). Identify the driver BEFORE the trip: journalctl -u memory-emergency-guard --since -2h | grep -iE 'episode|psi', then scripts/io-attribution.sh for the top cgroups; trip fires at 8 episodes.' has been TRIGGERED
Dec 02 05:53:40 evo-x2 gatus[103996]: 2026/12/02 05:53:40 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard PSI Episodes with description='Memory guard PSI episode bucket is at/above HALF its Zone-5 trip count — episodic avg10 stall episodes are accumulating toward an emergency trip (the 2026-08-31 pre-freeze signature: recurring spikes while avg60 stayed low). Identify the driver BEFORE the trip: journalctl -u memory-emergency-guard --since -2h | grep -iE 'episode|psi', then scripts/io-attribution.sh for the top cgroups; trip fires at 8 episodes.' has been TRIGGERED
Dec 02 05:53:42 evo-x2 gatus[103996]: 2026/12/02 05:53:42 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=User Slice Memory with description='user-1000.slice memory exceeds 72G (90% of its MemoryHigh=80G). Throttling starts at 80G, hard kill at 90G. Desktop + crush-agent sessions legitimately use 40-60G; act only if PSI/zram also degrade (memory-emergency-guard owns real pressure).' has been TRIGGERED
Dec 02 05:53:42 evo-x2 gatus[103996]: 2026/12/02 05:53:42 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=User Slice Memory with description='user-1000.slice memory exceeds 72G (90% of its MemoryHigh=80G). Throttling starts at 80G, hard kill at 90G. Desktop + crush-agent sessions legitimately use 40-60G; act only if PSI/zram also degrade (memory-emergency-guard owns real pressure).' has been TRIGGERED
Dec 02 05:53:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:54:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:54:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:55:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:55:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:55:53 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 278ms CPU time over 1.848s wall clock time, 6M memory peak, 1.1M read from disk, 4K written to disk.
Dec 02 05:56:27 evo-x2 memory-emergency-guard-check[1593461]: MEMORY EMERGENCY IO-TOP (trip #13999, zone 6, 3s sample): system.slice @360MB/s [slice], system.slice/restic-backups-app-dumps.service @127MB/s [no pattern], system.slice/system-health-metrics.service @69MB/s [pattern], system.slice/tq-agent-pool.service @64MB/s [pattern], user.slice @54MB/s [slice], user.slice/user-1000.slice @53MB/s [slice]
Dec 02 05:56:27 evo-x2 memory-emergency-guard-check[1593461]: MEMORY EMERGENCY IO-PAUSE (trip #13999, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1796186851), no action this cycle — pressure persists under an already-paused tree (26 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @360MB/s [slice], system.slice/restic-backups-app-dumps.service @127MB/s [no pattern], system.slice/system-health-metrics.service @69MB/s [pattern], system.slice/tq-agent-pool.service @64MB/s [pattern], user.slice @54MB/s [slice], user.slice/user-1000.slice @53MB/s [slice])
Dec 02 05:56:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:56:28 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.690s CPU time over 6.314s wall clock time, 24.6M memory peak, 1.4M read from disk, 156K written to disk.
Dec 02 05:56:54 evo-x2 memory-emergency-guard-check[1622207]: MEMORY EMERGENCY still active (I/O PSI some avg60=45.00% sustained (max disk busy 98.2%, MemAvailable=21.7% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (31s < 150s, 119s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 05:56:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:57:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:59:08 evo-x2 88mxaf1ihj9cgs722wy31m5993z6gipv-monitor365-start[1775284]:   2026-12-02T04:59:08.847213Z  WARN  New scheduled job detected, identifier: memory-emergency-guard.timer, source: systemd_timer
Dec 02 05:59:14 evo-x2 memory-emergency-guard-check[1715743]: MEMORY EMERGENCY IO-TOP (trip #14000, zone 6, 3s sample): system.slice @455MB/s [slice], user.slice @64MB/s [slice], user.slice/user-1000.slice @63MB/s [slice], system.slice/signoz-evaluator-deadman.service @42MB/s [no pattern], system.slice/tq-agent-pool.service @41MB/s [pattern], system.slice/monitor365-server-watchdog.service @41MB/s [no pattern]
Dec 02 05:59:14 evo-x2 memory-emergency-guard-check[1715743]: MEMORY EMERGENCY IO-PAUSE (trip #14000, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1796186851), no action this cycle — pressure persists under an already-paused tree (35 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @455MB/s [slice], user.slice @64MB/s [slice], user.slice/user-1000.slice @63MB/s [slice], system.slice/signoz-evaluator-deadman.service @42MB/s [no pattern], system.slice/tq-agent-pool.service @41MB/s [pattern], system.slice/monitor365-server-watchdog.service @41MB/s [no pattern])
Dec 02 05:59:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 05:59:15 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.197s CPU time over 14.486s wall clock time, 25.1M memory peak, 10.6M read from disk, 80K written to disk.
Dec 02 05:59:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:00:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:00:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:01:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:01:55 evo-x2 memory-emergency-guard-check[1904213]: MEMORY EMERGENCY io escalation: 3 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 02 06:02:01 evo-x2 memory-emergency-guard-check[1904213]: MEMORY EMERGENCY IO-TOP (trip #14001, zone 6, 3s sample): system.slice @542MB/s [slice], system.slice/tq-agent-pool.service @161MB/s [pattern], system.slice/system-health-metrics.service @125MB/s [pattern], system.slice/cvagent-scan.service @59MB/s [no pattern], system.slice/mail-relay-verdicts.service @38MB/s [no pattern], system.slice/nix-daemon.service @34MB/s [pattern]
Dec 02 06:02:01 evo-x2 memory-emergency-guard-check[1904213]: IO-PAUSE skip: pgid 2618 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (10 groups in this cgroup)
Dec 02 06:02:01 evo-x2 memory-emergency-guard-check[1904213]: IO-PAUSE skip: pgid 4136088 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (10 groups in this cgroup)
Dec 02 06:02:01 evo-x2 memory-emergency-guard-check[1904213]: IO-PAUSE skip: pgid 4116467 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (10 groups in this cgroup)
Dec 02 06:02:01 evo-x2 memory-emergency-guard-check[1904213]: IO-PAUSE skip: pgid 1018422 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (10 groups in this cgroup)
Dec 02 06:02:01 evo-x2 memory-emergency-guard-check[1904213]: IO-PAUSE skip: pgid 1019207 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (10 groups in this cgroup)
Dec 02 06:02:01 evo-x2 memory-emergency-guard-check[1904213]: IO-PAUSE skip: pgid 1299322 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (10 groups in this cgroup)
Dec 02 06:02:01 evo-x2 memory-emergency-guard-check[1904213]: IO-PAUSE skip: pgid 1827344 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (10 groups in this cgroup)
Dec 02 06:02:01 evo-x2 memory-emergency-guard-check[1904213]: IO-PAUSE skip: pgid 1827378 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (10 groups in this cgroup)
Dec 02 06:02:02 evo-x2 memory-emergency-guard-check[1904213]: MEMORY EMERGENCY IO-PAUSE (trip #14001, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1796186851), no action this cycle — pressure persists under an already-paused tree (8 headless process group(s) beside other groups were not I/O-stalled in the trip sample (3 passes, bar 1): bystanders are never pausable; movers: system.slice @542MB/s [slice], system.slice/tq-agent-pool.service @161MB/s [pattern], system.slice/system-health-metrics.service @125MB/s [pattern], system.slice/cvagent-scan.service @59MB/s [no pattern], system.slice/mail-relay-verdicts.service @38MB/s [no pattern], system.slice/nix-daemon.service @34MB/s [pattern])
Dec 02 06:02:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:02:03 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.954s CPU time over 10.850s wall clock time, 27M memory peak, 1020K read from disk, 224K written to disk.
Dec 02 06:02:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:02:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:03:16 evo-x2 gatus[103996]: 2026/12/02 06:03:16 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 02 06:03:16 evo-x2 gatus[103996]: 2026/12/02 06:03:16 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 02 06:03:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:04:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:04:35 evo-x2 memory-emergency-guard-check[2039890]: MEMORY EMERGENCY io escalation: 4 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 02 06:04:38 evo-x2 memory-emergency-guard-check[2039890]: MEMORY EMERGENCY IO-TOP (trip #14002, zone 6, 3s sample): system.slice @360MB/s [slice], system.slice/tq-agent-pool.service @176MB/s [pattern], user.slice @115MB/s [slice], user.slice/user-1000.slice @113MB/s [slice], user.slice/user-1000.slice/session-3241.scope @102MB/s [pattern], system.slice/system-health-metrics.service @38MB/s [pattern]
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 2618 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (11 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 4136088 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (11 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 4116467 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (11 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 1018422 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (11 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 1019207 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (11 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 1827344 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (11 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 1827378 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (11 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 2015583 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 2015601 in user.slice/user-1000.slice/session-3241.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 2020730 in user.slice/user-1000.slice/session-3241.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 3504422 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 3631536 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 213470 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 1032628 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 1272548 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 1779173 in user.slice/user-1000.slice/session-3241.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 1797251 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 1889118 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 1990364 in user.slice/user-1000.slice/session-3241.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: IO-PAUSE skip: pgid 2039263 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 06:04:39 evo-x2 memory-emergency-guard-check[2039890]: MEMORY EMERGENCY IO-PAUSE (trip #14002, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1796186851), no action this cycle — pressure persists under an already-paused tree (4 matching process group(s) hold a controlling TTY, owner-interactive work is never pausable; movers: system.slice @360MB/s [slice], system.slice/tq-agent-pool.service @176MB/s [pattern], user.slice @115MB/s [slice], user.slice/user-1000.slice @113MB/s [slice], user.slice/user-1000.slice/session-3241.scope @102MB/s [pattern], system.slice/system-health-metrics.service @38MB/s [pattern])
Dec 02 06:04:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:04:40 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.837s CPU time over 7.514s wall clock time, 25M memory peak, 116K read from disk, 216K written to disk.
Dec 02 06:05:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:05:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:06:05 evo-x2 memory-emergency-guard-check[2106568]: MEMORY EMERGENCY io drained (io PSI some avg60=33.74% < 40%) — churn units re-armed (re-arm #628)
Dec 02 06:06:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:07:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:07:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:08:07 evo-x2 memory-emergency-guard-check[2203595]: MEMORY EMERGENCY io escalation: 5 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 02 06:08:11 evo-x2 memory-emergency-guard-check[2203595]: MEMORY EMERGENCY IO-TOP (trip #14003, zone 6, 3s sample): system.slice @300MB/s [slice], system.slice/system-health-metrics.service @114MB/s [pattern], system.slice/nix-daemon.service @93MB/s [pattern], user.slice @64MB/s [slice], user.slice/user-1000.slice @60MB/s [slice], system.slice/mail-relay-verdicts.service @35MB/s [no pattern]
Dec 02 06:08:12 evo-x2 memory-emergency-guard-check[2203595]: IO-PAUSE skip: pgid 2111925 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (3 groups in this cgroup)
Dec 02 06:08:12 evo-x2 memory-emergency-guard-check[2203595]: IO-PAUSE skip: pgid 2288 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (31 groups in this cgroup)
Dec 02 06:08:12 evo-x2 memory-emergency-guard-check[2203595]: IO-PAUSE skip: pgid 4116700 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (31 groups in this cgroup)
Dec 02 06:08:12 evo-x2 memory-emergency-guard-check[2203595]: IO-PAUSE skip: pgid 213590 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (31 groups in this cgroup)
Dec 02 06:08:12 evo-x2 memory-emergency-guard-check[2203595]: IO-PAUSE skip: pgid 364520 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (31 groups in this cgroup)
Dec 02 06:08:12 evo-x2 memory-emergency-guard-check[2203595]: IO-PAUSE skip: pgid 783970 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (31 groups in this cgroup)
Dec 02 06:08:12 evo-x2 memory-emergency-guard-check[2203595]: IO-PAUSE skip: pgid 974616 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (31 groups in this cgroup)
Dec 02 06:08:12 evo-x2 memory-emergency-guard-check[2203595]: IO-PAUSE skip: pgid 1126765 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (31 groups in this cgroup)
Dec 02 06:08:12 evo-x2 memory-emergency-guard-check[2203595]: IO-PAUSE skip: pgid 1449081 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (31 groups in this cgroup)
Dec 02 06:08:12 evo-x2 memory-emergency-guard-check[2203595]: MEMORY EMERGENCY IO-PAUSE (trip #14003, zone 6): SIGSTOPped 8 headless driver process group(s) 2161472 2192968 518041 625949 721960 1269015 1504845 1520209 [drivers: system.slice/system-health-metrics.service(pgid 2161472, D 4/4) system.slice/system-health-metrics.service(pgid 2192968, D 4/4) system.slice/nix-daemon.service(pgid 518041, D 3/4) system.slice/nix-daemon.service(pgid 625949, D 1/4) system.slice/nix-daemon.service(pgid 721960, D 4/4) system.slice/nix-daemon.service(pgid 1269015, D 4/4) system.slice/nix-daemon.service(pgid 1504845, D 4/4) system.slice/nix-daemon.service(pgid 1520209, D 4/4) ] — sockets stay SERVING; attribution: system.slice +55438MB, system.slice/tq-agent-pool.service +11419MB, system.slice/nix-daemon.service +11231MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s; the pause cap (8 groups) is reached, further drivers stay running until a later trip
Dec 02 06:08:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:08:12 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.149s CPU time over 6.576s wall clock time, 26.1M memory peak, 844K read from disk, 268K written to disk.
Dec 02 06:08:37 evo-x2 memory-emergency-guard-check[2227053]: GUARD CHURN-REARM HELD: io PSI some avg60=35.97% is under the 40% bar but the churn units were stopped 30s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 06:08:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:09:08 evo-x2 memory-emergency-guard-check[2253386]: GUARD CHURN-REARM HELD: io PSI some avg60=35.53% is under the 40% bar but the churn units were stopped 61s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 06:09:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:09:37 evo-x2 memory-emergency-guard-check[2289656]: GUARD CHURN-REARM HELD: io PSI some avg60=34.51% is under the 40% bar but the churn units were stopped 91s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 06:09:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:10:08 evo-x2 memory-emergency-guard-check[2322250]: GUARD CHURN-REARM HELD: io PSI some avg60=35.10% is under the 40% bar but the churn units were stopped 121s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 06:10:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:10:37 evo-x2 memory-emergency-guard-check[2363873]: MEMORY EMERGENCY io drained (io PSI some avg60=34.23% < 40%) — churn units re-armed (re-arm #629)
Dec 02 06:10:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:11:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:11:39 evo-x2 memory-emergency-guard-check[2447831]: MEMORY EMERGENCY io escalation: 6 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 02 06:11:46 evo-x2 memory-emergency-guard-check[2447831]: MEMORY EMERGENCY IO-TOP (trip #14004, zone 6, 3s sample): system.slice @854MB/s [slice], system.slice/tq-agent-pool.service @497MB/s [pattern], system.slice/system-health-metrics.service @112MB/s [pattern], user.slice/user-1000.slice @70MB/s [slice], user.slice @70MB/s [slice], system.slice/overview.service @58MB/s [no pattern]
Dec 02 06:11:46 evo-x2 memory-emergency-guard-check[2447831]: IO-PAUSE skip: pgid 2618 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (9 groups in this cgroup)
Dec 02 06:11:46 evo-x2 memory-emergency-guard-check[2447831]: IO-PAUSE skip: pgid 4116467 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (9 groups in this cgroup)
Dec 02 06:11:46 evo-x2 memory-emergency-guard-check[2447831]: IO-PAUSE skip: pgid 1012310 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (9 groups in this cgroup)
Dec 02 06:11:46 evo-x2 memory-emergency-guard-check[2447831]: IO-PAUSE skip: pgid 1018422 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (9 groups in this cgroup)
Dec 02 06:11:46 evo-x2 memory-emergency-guard-check[2447831]: IO-PAUSE skip: pgid 1019207 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (9 groups in this cgroup)
Dec 02 06:11:46 evo-x2 memory-emergency-guard-check[2447831]: IO-PAUSE skip: pgid 2459454 in system.slice/tq-agent-pool.service was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (9 groups in this cgroup)
Dec 02 06:11:46 evo-x2 memory-emergency-guard-check[2447831]: MEMORY EMERGENCY IO-PAUSE (trip #14004, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1796186851), no action this cycle — pressure persists under an already-paused tree (6 headless process group(s) beside other groups were not I/O-stalled in the trip sample (6 passes, bar 2): bystanders are never pausable; movers: system.slice @854MB/s [slice], system.slice/tq-agent-pool.service @497MB/s [pattern], system.slice/system-health-metrics.service @112MB/s [pattern], user.slice/user-1000.slice @70MB/s [slice], user.slice @70MB/s [slice], system.slice/overview.service @58MB/s [no pattern])
Dec 02 06:11:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:11:46 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.595s CPU time over 9.981s wall clock time, 26.1M memory peak, 276K read from disk, 176K written to disk.
Dec 02 06:12:08 evo-x2 memory-emergency-guard-check[2478380]: MEMORY EMERGENCY still active (I/O PSI some avg60=45.97% sustained (max disk busy 95.2%, MemAvailable=21.9% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 06:12:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:12:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:13:08 evo-x2 memory-emergency-guard-check[2520745]: GUARD CHURN-REARM HELD: io PSI some avg60=34.82% is under the 40% bar but the churn units were stopped 90s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 06:13:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:13:37 evo-x2 memory-emergency-guard-check[2547968]: GUARD CHURN-REARM HELD: io PSI some avg60=34.05% is under the 40% bar but the churn units were stopped 120s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 06:13:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:14:08 evo-x2 memory-emergency-guard-check[2580160]: MEMORY EMERGENCY io drained (io PSI some avg60=31.88% < 40%) — churn units re-armed (re-arm #630)
Dec 02 06:14:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:14:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:15:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:15:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:16:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:16:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:17:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:17:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:18:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:18:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:19:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:19:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:20:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:20:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:21:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:21:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:22:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:22:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:23:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:23:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:24:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:24:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:25:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:25:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:26:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:26:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:27:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:27:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:28:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:28:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:29:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:29:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:30:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:30:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:31:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:31:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:32:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:32:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:33:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:33:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:34:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:34:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:35:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:35:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:36:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:36:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:37:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:37:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:38:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:38:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:39:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:39:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:40:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:40:39 evo-x2 memory-emergency-guard-check[3851942]: MEMORY EMERGENCY IO-RESUME: SIGCONTinued 6 paused driver process group(s) — io PSI some avg60=7.31% < 20% sustained 600s
Dec 02 06:40:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:41:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:41:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:42:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:42:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:43:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:43:31 evo-x2 systemd[1582]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: MEMORY GUARD DEAD" "memory-emergency-guard metrics are missing/stale (-1s old). The automated freeze protection is DOWN. systemctl status memory-emergency-guard".
Dec 02 06:43:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:44:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:44:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:45:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:45:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:46:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:46:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:47:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:47:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:48:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:48:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:49:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:49:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:50:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:50:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:51:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:51:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:52:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:52:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:53:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:53:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:54:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:54:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:55:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:55:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:56:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:56:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:57:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:57:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:58:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:58:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 06:59:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:00:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:00:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:01:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:02:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:02:02 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 273ms CPU time over 2.578s wall clock time, 4.8M memory peak, 1.5M read from disk, 4K written to disk.
Dec 02 07:02:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:03:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:03:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:04:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:04:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:05:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:05:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:06:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:06:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:07:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:07:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:08:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:08:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:09:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:09:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:10:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:10:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:11:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:11:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:12:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:12:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:13:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:13:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:14:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:14:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:15:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:15:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:16:02 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:16:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:17:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:17:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:18:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:18:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:19:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:19:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:20:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:20:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:21:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:21:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:22:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:22:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:23:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:23:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:24:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:24:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:25:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:25:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:26:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:26:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:27:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:27:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:28:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:28:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:29:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:29:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:30:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:30:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:31:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:31:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:32:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:32:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:33:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:33:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:34:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:34:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:35:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:35:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:36:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:36:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:37:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:37:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:38:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:38:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:39:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:39:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:40:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:40:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:41:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:41:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:42:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:42:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:43:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:43:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:44:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:44:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:45:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:45:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:46:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:46:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:47:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:47:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:48:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:48:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:49:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:49:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:50:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:50:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:51:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:51:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:52:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:52:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:53:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:53:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:54:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:54:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:55:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:55:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:56:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:56:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:57:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:57:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:57:41 evo-x2 gatus[103996]: 2026/12/02 07:57:41 [watchdog.monitorEndpoint] Canceling current execution of group=Monitoring; endpoint=Memory Emergency Guard; key=monitoring_memory-emergency-guard
Dec 02 07:58:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:58:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:59:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 07:59:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:00:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:00:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:01:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:01:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:02:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:02:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:03:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:03:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:04:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:04:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:05:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:05:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:06:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:06:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:07:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:07:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:08:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:08:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:09:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:09:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:10:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:10:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:11:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:11:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:12:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:12:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:13:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:13:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:14:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:14:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:15:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:15:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:16:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:16:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:17:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:17:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:18:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:18:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:19:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:19:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:20:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:20:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:21:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:21:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:22:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:22:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:23:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:23:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:24:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:24:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:25:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:25:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:26:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:26:38 evo-x2 gatus[84110]: 2026/12/02 08:26:38 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=BTRFS Scrub Staleness with description='BTRFS scrub coverage is dark: no scrub has FINISHED on /, /data or /mnt/hot within the 10-day budget (weekly cadence + storm grace), or the last scrub on one of them was interrupted (the collector counts an interrupted or never-started scrub as stale at once). Guard-deferred windows no longer catch up at boot (Persistent=false since 2026-10-01) — check 'btrfs scrub status /' and '/data' and '/mnt/hot', the btrfs-scrub@ timers ('systemctl list-timers btrfs-scrub@*'), and the memory-emergency-guard journal for sustained IO storms. If the storm has drained, 'sudo systemctl start btrfs-scrub@-.service btrfs-scrub@data.service btrfs-scrub@mnt-hot.service' re-arms coverage (one scrub runs at a time and the scrub guard re-checks pressure at each start).' has been TRIGGERED
Dec 02 08:26:38 evo-x2 gatus[84110]: 2026/12/02 08:26:38 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=BTRFS Scrub Staleness with description='BTRFS scrub coverage is dark: no scrub has FINISHED on /, /data or /mnt/hot within the 10-day budget (weekly cadence + storm grace), or the last scrub on one of them was interrupted (the collector counts an interrupted or never-started scrub as stale at once). Guard-deferred windows no longer catch up at boot (Persistent=false since 2026-10-01) — check 'btrfs scrub status /' and '/data' and '/mnt/hot', the btrfs-scrub@ timers ('systemctl list-timers btrfs-scrub@*'), and the memory-emergency-guard journal for sustained IO storms. If the storm has drained, 'sudo systemctl start btrfs-scrub@-.service btrfs-scrub@data.service btrfs-scrub@mnt-hot.service' re-arms coverage (one scrub runs at a time and the scrub guard re-checks pressure at each start).' has been TRIGGERED
Dec 02 08:26:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:27:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:27:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:28:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:28:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:29:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:29:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:30:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:30:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:31:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:31:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:32:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:32:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:33:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:33:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:34:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:34:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:35:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:35:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:36:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:36:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:37:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:37:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:38:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:38:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:39:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:39:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:40:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:40:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:41:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:41:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:42:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:42:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:43:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:43:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:44:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:44:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:45:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:45:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:46:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:46:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:47:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:47:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:48:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:48:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:49:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:49:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:50:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:50:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:51:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:51:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:52:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:52:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:53:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:53:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:54:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:54:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:55:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:55:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:56:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:56:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:57:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:57:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:58:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:58:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:59:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 08:59:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:00:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:00:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:01:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:01:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:02:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:02:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:03:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:03:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:04:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:04:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:05:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:05:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:06:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:06:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:07:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:07:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:08:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:08:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:09:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:09:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:10:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:10:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:11:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:11:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:12:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:12:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:13:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:13:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:14:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:14:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:15:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:15:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:16:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:16:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:17:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:17:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:18:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:18:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:19:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:19:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:20:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:20:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:21:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:22:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:22:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:22:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:23:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:23:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:24:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:24:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:25:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:25:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:26:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:26:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:27:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:27:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:28:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:28:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:29:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:29:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:30:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:30:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:31:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:31:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:32:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:32:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:33:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:33:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:34:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:34:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:35:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:36:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:36:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:37:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:37:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:38:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:38:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:39:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:39:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:40:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:40:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:41:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:41:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:42:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:42:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:43:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:43:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:44:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:44:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:45:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:45:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:46:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:46:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:47:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:47:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:48:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:48:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:49:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:49:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:50:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:50:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:51:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:51:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:52:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:52:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:53:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:53:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:54:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:54:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:55:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:55:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:56:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:56:34 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:57:04 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:57:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:58:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:58:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:59:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 09:59:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:00:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:00:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:01:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: MEMORY EMERGENCY IO-TOP (trip #14005, zone 6, 3s sample): user.slice/user-1000.slice @36MB/s [slice], user.slice @36MB/s [slice], user.slice/user-1000.slice/session-3122.scope @31MB/s [pattern], system.slice @10MB/s [slice], system.slice/clickhouse.service @4MB/s [no pattern], user.slice/user-1000.slice/session-1691.scope @4MB/s [pattern]
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 907880 in user.slice/user-1000.slice/session-3122.scope was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 907884 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 2905006 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 3016746 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 3016747 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 3016790 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 3017157 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 3040174 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 3046268 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 3048105 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 3048435 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 3056975 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 3057232 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 3058027 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: IO-PAUSE skip: pgid 3058791 in user.slice/user-1000.slice/session-3122.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:01:40 evo-x2 memory-emergency-guard-check[3049239]: MEMORY EMERGENCY IO-PAUSE (trip #14005, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (14 matching process group(s) hold a controlling TTY, owner-interactive work is never pausable; movers: user.slice/user-1000.slice @36MB/s [slice], user.slice @36MB/s [slice], user.slice/user-1000.slice/session-3122.scope @31MB/s [pattern], system.slice @10MB/s [slice], system.slice/clickhouse.service @4MB/s [no pattern], user.slice/user-1000.slice/session-1691.scope @4MB/s [pattern])
Dec 02 10:01:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:01:40 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.459s CPU time over 5.657s wall clock time, 23.5M memory peak, 4K read from disk, 224K written to disk.
Dec 02 10:02:05 evo-x2 memory-emergency-guard-check[3071642]: MEMORY EMERGENCY still active (I/O PSI some avg60=52.93% sustained (max disk busy 98.5%, MemAvailable=60.1% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 10:02:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:02:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:03:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:03:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:04:08 evo-x2 memory-emergency-guard-check[3143203]: MEMORY EMERGENCY IO-TOP (trip #14006, zone 6, 3s sample): system.slice @180MB/s [slice], system.slice/overview.service @170MB/s [no pattern], user.slice/user-1000.slice @20MB/s [slice], user.slice @20MB/s [slice], user.slice/user-1000.slice/session-3122.scope @20MB/s [pattern], system.slice/cv-server.service @7MB/s [no pattern]
Dec 02 10:04:08 evo-x2 memory-emergency-guard-check[3143203]: MEMORY EMERGENCY IO-PAUSE (trip #14006, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (6 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @180MB/s [slice], system.slice/overview.service @170MB/s [no pattern], user.slice/user-1000.slice @20MB/s [slice], user.slice @20MB/s [slice], user.slice/user-1000.slice/session-3122.scope @20MB/s [pattern], system.slice/cv-server.service @7MB/s [no pattern])
Dec 02 10:04:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:04:09 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.925s CPU time over 3.422s wall clock time, 24.5M memory peak, 236K written to disk.
Dec 02 10:04:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:05:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:05:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:06:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:06:39 evo-x2 memory-emergency-guard-check[3254103]: MEMORY EMERGENCY IO-TOP (trip #14007, zone 6, 3s sample): system.slice @2MB/s [slice], user.slice @2MB/s [slice], user.slice/user-1000.slice @1MB/s [slice], system.slice/clickhouse.service @1MB/s [no pattern], system.slice/systemd-journald.service @1MB/s [no pattern], user.slice/user-1000.slice/session-3122.scope @1MB/s [pattern]
Dec 02 10:06:39 evo-x2 memory-emergency-guard-check[3254103]: MEMORY EMERGENCY IO-PAUSE (trip #14007, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (6 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @2MB/s [slice], user.slice @2MB/s [slice], user.slice/user-1000.slice @1MB/s [slice], system.slice/clickhouse.service @1MB/s [no pattern], system.slice/systemd-journald.service @1MB/s [no pattern], user.slice/user-1000.slice/session-3122.scope @1MB/s [pattern])
Dec 02 10:06:39 evo-x2 memory-emergency-guard-check[3254103]: MEMORY EMERGENCY SEV1 IO-PAUSE DISARMED (trip #14007, zone 6): 3 consecutive zone-6 trips matched NO pausable tree (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — the IO-PAUSE action is structurally disarmed; extend ioPause.cgroupPatterns to the attributed writer
Dec 02 10:06:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:06:39 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.064s CPU time over 3.647s wall clock time, 23M memory peak, 232K written to disk.
Dec 02 10:06:46 evo-x2 systemd[1582]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: IO-PAUSE DISARMED" "memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 3 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Dec 02 10:07:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:07:25 evo-x2 gatus[84110]: 2026/12/02 10:07:25 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 02 10:07:25 evo-x2 gatus[84110]: 2026/12/02 10:07:25 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 02 10:07:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:08:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:08:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:09:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:09:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:10:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:10:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:11:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:11:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:12:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:12:39 evo-x2 memory-emergency-guard-check[3437433]: MEMORY EMERGENCY IO-TOP (trip #14008, zone 6, 3s sample): system.slice @68MB/s [slice], system.slice/llama-chat.service @57MB/s [pattern], user.slice @7MB/s [slice], user.slice/user-1000.slice @7MB/s [slice], system.slice/projects-management-automation.service @2MB/s [no pattern], user.slice/user-1000.slice/session-3130.scope @2MB/s [pattern]
Dec 02 10:12:39 evo-x2 memory-emergency-guard-check[3437433]: IO-PAUSE skip: pgid 3307380 in system.slice/llama-chat.service was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (2 groups in this cgroup)
Dec 02 10:12:39 evo-x2 memory-emergency-guard-check[3437433]: MEMORY EMERGENCY IO-PAUSE (trip #14008, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (1 headless process group(s) beside other groups were not I/O-stalled in the trip sample (8 passes, bar 2): bystanders are never pausable; movers: system.slice @68MB/s [slice], system.slice/llama-chat.service @57MB/s [pattern], user.slice @7MB/s [slice], user.slice/user-1000.slice @7MB/s [slice], system.slice/projects-management-automation.service @2MB/s [no pattern], user.slice/user-1000.slice/session-3130.scope @2MB/s [pattern])
Dec 02 10:12:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:12:39 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.170s CPU time over 3.493s wall clock time, 25.3M memory peak, 36K read from disk, 236K written to disk.
Dec 02 10:13:06 evo-x2 memory-emergency-guard-check[3470317]: MEMORY EMERGENCY still active (I/O PSI some avg60=60.76% sustained (max disk busy 98.6%, MemAvailable=35.0% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 10:13:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:13:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:14:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:14:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:15:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:15:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:16:12 evo-x2 memory-emergency-guard-check[3681956]: MEMORY EMERGENCY IO-TOP (trip #14009, zone 6, 3s sample): system.slice @330MB/s [slice], system.slice/signoz-evaluator-deadman.service @82MB/s [no pattern], system.slice/inboxclean-canary-metrics.service @80MB/s [no pattern], system.slice/mail-relay-verdicts.service @78MB/s [no pattern], system.slice/overview.service @63MB/s [no pattern], user.slice @26MB/s [slice]
Dec 02 10:16:12 evo-x2 memory-emergency-guard-check[3681956]: MEMORY EMERGENCY IO-PAUSE (trip #14009, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (15 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @330MB/s [slice], system.slice/signoz-evaluator-deadman.service @82MB/s [no pattern], system.slice/inboxclean-canary-metrics.service @80MB/s [no pattern], system.slice/mail-relay-verdicts.service @78MB/s [no pattern], system.slice/overview.service @63MB/s [no pattern], user.slice @26MB/s [slice])
Dec 02 10:16:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:16:12 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.853s CPU time over 6.381s wall clock time, 25.7M memory peak, 4K read from disk, 132K written to disk.
Dec 02 10:16:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:17:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:17:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:18:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:18:40 evo-x2 memory-emergency-guard-check[3860427]: MEMORY EMERGENCY IO-TOP (trip #14010, zone 6, 3s sample): user.slice @162MB/s [slice], user.slice/user-1000.slice @162MB/s [slice], user.slice/user-1000.slice/session-3241.scope @130MB/s [pattern], system.slice @118MB/s [slice], system.slice/overview.service @89MB/s [no pattern], user.slice/user-1000.slice/session-3193.scope @24MB/s [pattern]
Dec 02 10:18:40 evo-x2 memory-emergency-guard-check[3860427]: IO-PAUSE skip: pgid 2015583 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 10:18:41 evo-x2 memory-emergency-guard-check[3860427]: IO-PAUSE skip: pgid 2015601 in user.slice/user-1000.slice/session-3241.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:18:41 evo-x2 memory-emergency-guard-check[3860427]: IO-PAUSE skip: pgid 2020730 in user.slice/user-1000.slice/session-3241.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:18:41 evo-x2 memory-emergency-guard-check[3860427]: IO-PAUSE skip: pgid 3504422 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 10:18:41 evo-x2 memory-emergency-guard-check[3860427]: IO-PAUSE skip: pgid 3658435 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 10:18:41 evo-x2 memory-emergency-guard-check[3860427]: IO-PAUSE skip: pgid 2054738 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 10:18:41 evo-x2 memory-emergency-guard-check[3860427]: IO-PAUSE skip: pgid 3608000 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 10:18:41 evo-x2 memory-emergency-guard-check[3860427]: IO-PAUSE skip: pgid 3796839 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 10:18:41 evo-x2 memory-emergency-guard-check[3860427]: IO-PAUSE skip: pgid 3859500 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 10:18:41 evo-x2 memory-emergency-guard-check[3860427]: IO-PAUSE skip: pgid 3859501 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 10:18:41 evo-x2 memory-emergency-guard-check[3860427]: MEMORY EMERGENCY IO-PAUSE (trip #14010, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (2 matching process group(s) hold a controlling TTY, owner-interactive work is never pausable; movers: user.slice @162MB/s [slice], user.slice/user-1000.slice @162MB/s [slice], user.slice/user-1000.slice/session-3241.scope @130MB/s [pattern], system.slice @118MB/s [slice], system.slice/overview.service @89MB/s [no pattern], user.slice/user-1000.slice/session-3193.scope @24MB/s [pattern])
Dec 02 10:18:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:18:41 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.694s CPU time over 4.155s wall clock time, 24.7M memory peak, 232K written to disk.
Dec 02 10:19:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:19:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:20:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:20:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:21:10 evo-x2 memory-emergency-guard-check[3972364]: MEMORY EMERGENCY IO-TOP (trip #14011, zone 6, 3s sample): system.slice @72MB/s [slice], user.slice @39MB/s [slice], user.slice/user-1000.slice @39MB/s [slice], system.slice/llama-chat.service @18MB/s [pattern], user.slice/user-1000.slice/session-3241.scope @13MB/s [pattern], user.slice/user-1000.slice/user@1000.service @9MB/s [no pattern]
Dec 02 10:21:11 evo-x2 memory-emergency-guard-check[3972364]: IO-PAUSE skip: pgid 3307380 in system.slice/llama-chat.service was not I/O-stalled in the trip sample (0 of 9 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (2 groups in this cgroup)
Dec 02 10:21:11 evo-x2 memory-emergency-guard-check[3972364]: MEMORY EMERGENCY IO-PAUSE (trip #14011, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (1 headless process group(s) beside other groups were not I/O-stalled in the trip sample (9 passes, bar 3): bystanders are never pausable; movers: system.slice @72MB/s [slice], user.slice @39MB/s [slice], user.slice/user-1000.slice @39MB/s [slice], system.slice/llama-chat.service @18MB/s [pattern], user.slice/user-1000.slice/session-3241.scope @13MB/s [pattern], user.slice/user-1000.slice/user@1000.service @9MB/s [no pattern])
Dec 02 10:21:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:21:11 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.416s CPU time over 3.817s wall clock time, 25M memory peak, 48K read from disk, 216K written to disk.
Dec 02 10:21:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:22:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:22:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:23:08 evo-x2 memory-emergency-guard-check[4041801]: MEMORY EMERGENCY still active (I/O PSI some avg60=61.05% sustained (max disk busy 100.0%, MemAvailable=17.5% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (120s < 150s, 30s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 10:23:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:23:25 evo-x2 gatus[84110]: 2026/12/02 10:23:25 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 02 10:23:25 evo-x2 gatus[84110]: 2026/12/02 10:23:25 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 02 10:23:41 evo-x2 memory-emergency-guard-check[4063325]: MEMORY EMERGENCY IO-TOP (trip #14012, zone 6, 3s sample): system.slice @265MB/s [slice], system.slice/overview.service @231MB/s [no pattern], user.slice @58MB/s [slice], user.slice/user-1000.slice @58MB/s [slice], user.slice/user-1000.slice/session-3130.scope @40MB/s [pattern], system.slice/hermes.service @20MB/s [no pattern]
Dec 02 10:23:41 evo-x2 memory-emergency-guard-check[4063325]: MEMORY EMERGENCY IO-PAUSE (trip #14012, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (34 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @265MB/s [slice], system.slice/overview.service @231MB/s [no pattern], user.slice @58MB/s [slice], user.slice/user-1000.slice @58MB/s [slice], user.slice/user-1000.slice/session-3130.scope @40MB/s [pattern], system.slice/hermes.service @20MB/s [no pattern])
Dec 02 10:23:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:23:41 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.356s CPU time over 3.853s wall clock time, 24.4M memory peak, 20K read from disk, 232K written to disk.
Dec 02 10:24:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:24:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:25:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:25:25 evo-x2 gatus[84110]: 2026/12/02 10:25:25 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 02 10:25:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:26:11 evo-x2 memory-emergency-guard-check[4164580]: MEMORY EMERGENCY IO-TOP (trip #14013, zone 6, 3s sample): system.slice @260MB/s [slice], user.slice @35MB/s [slice], user.slice/user-1000.slice @35MB/s [slice], user.slice/user-1000.slice/session-3241.scope @16MB/s [pattern], user.slice/user-1000.slice/user@1000.service @7MB/s [no pattern], user.slice/user-1000.slice/session-1691.scope @6MB/s [pattern]
Dec 02 10:26:11 evo-x2 memory-emergency-guard-check[4164580]: MEMORY EMERGENCY IO-PAUSE (trip #14013, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (30 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @260MB/s [slice], user.slice @35MB/s [slice], user.slice/user-1000.slice @35MB/s [slice], user.slice/user-1000.slice/session-3241.scope @16MB/s [pattern], user.slice/user-1000.slice/user@1000.service @7MB/s [no pattern], user.slice/user-1000.slice/session-1691.scope @6MB/s [pattern])
Dec 02 10:26:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:26:11 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.429s CPU time over 3.734s wall clock time, 25.5M memory peak, 100K read from disk, 264K written to disk.
Dec 02 10:26:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:27:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:27:31 evo-x2 gatus[84110]: 2026/12/02 10:27:31 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 02 10:27:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:28:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:28:43 evo-x2 memory-emergency-guard-check[77279]: MEMORY EMERGENCY IO-TOP (trip #14014, zone 6, 3s sample): system.slice @226MB/s [slice], system.slice/overview.service @203MB/s [no pattern], user.slice @69MB/s [slice], user.slice/user-975.slice/user@975.service @61MB/s [no pattern], user.slice/user-975.slice @61MB/s [slice], user.slice/user-1000.slice @8MB/s [slice]
Dec 02 10:28:43 evo-x2 memory-emergency-guard-check[77279]: MEMORY EMERGENCY IO-PAUSE (trip #14014, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (30 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @226MB/s [slice], system.slice/overview.service @203MB/s [no pattern], user.slice @69MB/s [slice], user.slice/user-975.slice/user@975.service @61MB/s [no pattern], user.slice/user-975.slice @61MB/s [slice], user.slice/user-1000.slice @8MB/s [slice])
Dec 02 10:28:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:28:43 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.690s CPU time over 3.959s wall clock time, 27M memory peak, 172K read from disk, 252K written to disk.
Dec 02 10:29:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:29:27 evo-x2 gatus[84110]: 2026/12/02 10:29:27 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 02 10:29:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:30:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:30:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:31:16 evo-x2 memory-emergency-guard-check[198708]: MEMORY EMERGENCY IO-TOP (trip #14015, zone 6, 3s sample): user.slice @56MB/s [slice], user.slice/user-1000.slice @56MB/s [slice], system.slice @44MB/s [slice], system.slice/llama-chat.service @15MB/s [pattern], user.slice/user-1000.slice/session-4098.scope @14MB/s [pattern], user.slice/user-1000.slice/user@1000.service @13MB/s [no pattern]
Dec 02 10:31:16 evo-x2 memory-emergency-guard-check[198708]: IO-PAUSE skip: pgid 84754 in user.slice/user-1000.slice/session-4098.scope was not I/O-stalled in the trip sample (0 of 5 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (5 groups in this cgroup)
Dec 02 10:31:16 evo-x2 memory-emergency-guard-check[198708]: IO-PAUSE skip: pgid 85399 in user.slice/user-1000.slice/session-4098.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:31:16 evo-x2 memory-emergency-guard-check[198708]: IO-PAUSE skip: pgid 91894 in user.slice/user-1000.slice/session-4098.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:31:16 evo-x2 memory-emergency-guard-check[198708]: IO-PAUSE skip: pgid 155518 in user.slice/user-1000.slice/session-4098.scope was not I/O-stalled in the trip sample (0 of 5 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (5 groups in this cgroup)
Dec 02 10:31:16 evo-x2 memory-emergency-guard-check[198708]: IO-PAUSE skip: pgid 169479 in user.slice/user-1000.slice/session-4098.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:31:16 evo-x2 memory-emergency-guard-check[198708]: MEMORY EMERGENCY IO-PAUSE (trip #14015, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (3 matching process group(s) hold a controlling TTY, owner-interactive work is never pausable; movers: user.slice @56MB/s [slice], user.slice/user-1000.slice @56MB/s [slice], system.slice @44MB/s [slice], system.slice/llama-chat.service @15MB/s [pattern], user.slice/user-1000.slice/session-4098.scope @14MB/s [pattern], user.slice/user-1000.slice/user@1000.service @13MB/s [no pattern])
Dec 02 10:31:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:31:17 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.324s CPU time over 4.491s wall clock time, 27.4M memory peak, 92K read from disk, 232K written to disk.
Dec 02 10:31:26 evo-x2 gatus[84110]: 2026/12/02 10:31:26 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 02 10:31:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:32:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:32:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:33:13 evo-x2 memory-emergency-guard-check[297792]: MEMORY EMERGENCY still active (I/O PSI some avg60=79.73% sustained (max disk busy 100.0%, MemAvailable=25.3% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (119s < 150s, 31s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 10:33:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:33:26 evo-x2 gatus[84110]: 2026/12/02 10:33:26 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 02 10:33:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:34:16 evo-x2 memory-emergency-guard-check[335744]: MEMORY EMERGENCY IO-TOP (trip #14016, zone 6, 3s sample): system.slice @331MB/s [slice], system.slice/signoz-migrator-guard-metrics.service @146MB/s [no pattern], system.slice/overview.service @86MB/s [no pattern], user.slice/user-1000.slice @9MB/s [slice], user.slice @9MB/s [slice], user.slice/user-1000.slice/session-3121.scope @4MB/s [pattern]
Dec 02 10:34:16 evo-x2 memory-emergency-guard-check[335744]: MEMORY EMERGENCY IO-PAUSE (trip #14016, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (22 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @331MB/s [slice], system.slice/signoz-migrator-guard-metrics.service @146MB/s [no pattern], system.slice/overview.service @86MB/s [no pattern], user.slice/user-1000.slice @9MB/s [slice], user.slice @9MB/s [slice], user.slice/user-1000.slice/session-3121.scope @4MB/s [pattern])
Dec 02 10:34:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:34:16 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.543s CPU time over 3.784s wall clock time, 26.3M memory peak, 4K read from disk, 240K written to disk.
Dec 02 10:34:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:35:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:35:26 evo-x2 gatus[84110]: 2026/12/02 10:35:26 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 02 10:35:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:36:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:36:46 evo-x2 memory-emergency-guard-check[459212]: MEMORY EMERGENCY IO-TOP (trip #14017, zone 6, 3s sample): system.slice @68MB/s [slice], system.slice/forgejo.service @37MB/s [no pattern], user.slice @32MB/s [slice], user.slice/user-1000.slice @32MB/s [slice], system.slice/system-paperless.slice @12MB/s [slice], system.slice/system-paperless.slice/paperless-task-queue.service @12MB/s [no pattern]
Dec 02 10:36:46 evo-x2 memory-emergency-guard-check[459212]: MEMORY EMERGENCY IO-PAUSE (trip #14017, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (31 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @68MB/s [slice], system.slice/forgejo.service @37MB/s [no pattern], user.slice @32MB/s [slice], user.slice/user-1000.slice @32MB/s [slice], system.slice/system-paperless.slice @12MB/s [slice], system.slice/system-paperless.slice/paperless-task-queue.service @12MB/s [no pattern])
Dec 02 10:36:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:36:46 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.307s CPU time over 3.494s wall clock time, 24.3M memory peak, 216K written to disk.
Dec 02 10:37:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:37:33 evo-x2 gatus[84110]: 2026/12/02 10:37:33 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Guard Trip Churn with description='Memory guard TRIP CHURN (>=6 trips in the last hour — the 2026-09-14 Zone 6 storm class; per-trip Discord pings are suppressed while this is active, this is the ONLY storm alert): zone 6: rank by io.pressure, not by IO-TOP bytes. Zones 1-5: a repeating trip→restore→re-trip loop is burning the restore budget and the machine is in a sustained storm. This is one message for the whole storm, NOT one per trip. Check, in order: (0) rank cgroups by io.pressure some avg60 (docs/agents/stability.md, IO-PSI attribution step 0): a terminal scope high in that list with io_uring fds and no D-state thread is the completion-wait phantom, which io.stat never names because it moves no bytes; (1) memory_emergency_guard_zone_trips_last_hour — which zone dominates; (2) the guard's per-trip io.stat attribution lines: journalctl -u memory-emergency-guard --since -2h | grep -E 'IO-TOP [(]trip|top io since' (IO-TOP ranks cgroups by bytes, zram swap-out included: its top mover is not necessarily the stalled task); (3) whether the sev1 desktop notify-tier churn context actually fired: journalctl -u sev1-bridge --since -2h | grep -i churn (it gates at >=2 trips/hour — if absent, the bridge is dead and Discord is the only channel); (4) restore state: memory_emergency_guard_restore_capped / trips_last_hour. Do NOT chase individual trips — shed the load the io.pressure ranking names, or wait for the drain (churn_mode returns to 0 and this alert resolves).' has been TRIGGERED
Dec 02 10:37:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:38:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:38:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:39:18 evo-x2 memory-emergency-guard-check[565080]: MEMORY EMERGENCY IO-TOP (trip #14018, zone 6, 3s sample): system.slice @145MB/s [slice], system.slice/signoz-migrator-guard-metrics.service @37MB/s [no pattern], system.slice/llama-vlm-cap-idle.service @35MB/s [no pattern], system.slice/overview.service @28MB/s [no pattern], user.slice @26MB/s [slice], user.slice/user-1000.slice @26MB/s [slice]
Dec 02 10:39:18 evo-x2 memory-emergency-guard-check[565080]: MEMORY EMERGENCY IO-PAUSE (trip #14018, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (19 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @145MB/s [slice], system.slice/signoz-migrator-guard-metrics.service @37MB/s [no pattern], system.slice/llama-vlm-cap-idle.service @35MB/s [no pattern], system.slice/overview.service @28MB/s [no pattern], user.slice @26MB/s [slice], user.slice/user-1000.slice @26MB/s [slice])
Dec 02 10:39:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:39:18 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.579s CPU time over 3.899s wall clock time, 22.6M memory peak, 4K read from disk, 232K written to disk.
Dec 02 10:39:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:40:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:40:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:41:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:41:48 evo-x2 memory-emergency-guard-check[747604]: MEMORY EMERGENCY IO-TOP (trip #14019, zone 6, 3s sample): user.slice @28MB/s [slice], user.slice/user-1000.slice @28MB/s [slice], system.slice @21MB/s [slice], user.slice/user-1000.slice/session-4060.scope @15MB/s [pattern], system.slice/forgejo.service @10MB/s [no pattern], user.slice/user-1000.slice/session-3121.scope @3MB/s [pattern]
Dec 02 10:41:48 evo-x2 memory-emergency-guard-check[747604]: IO-PAUSE skip: pgid 3318042 in user.slice/user-1000.slice/session-4060.scope was not I/O-stalled in the trip sample (0 of 8 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (5 groups in this cgroup)
Dec 02 10:41:48 evo-x2 memory-emergency-guard-check[747604]: IO-PAUSE skip: pgid 3318145 in user.slice/user-1000.slice/session-4060.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:41:48 evo-x2 memory-emergency-guard-check[747604]: IO-PAUSE skip: pgid 3321166 in user.slice/user-1000.slice/session-4060.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:41:48 evo-x2 memory-emergency-guard-check[747604]: IO-PAUSE skip: pgid 3326493 in user.slice/user-1000.slice/session-4060.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:41:48 evo-x2 memory-emergency-guard-check[747604]: IO-PAUSE skip: pgid 3326494 in user.slice/user-1000.slice/session-4060.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:41:48 evo-x2 memory-emergency-guard-check[747604]: MEMORY EMERGENCY IO-PAUSE (trip #14019, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (4 matching process group(s) hold a controlling TTY, owner-interactive work is never pausable; movers: user.slice @28MB/s [slice], user.slice/user-1000.slice @28MB/s [slice], system.slice @21MB/s [slice], user.slice/user-1000.slice/session-4060.scope @15MB/s [pattern], system.slice/forgejo.service @10MB/s [no pattern], user.slice/user-1000.slice/session-3121.scope @3MB/s [pattern])
Dec 02 10:41:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:41:48 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.490s CPU time over 3.901s wall clock time, 21.9M memory peak, 232K written to disk.
Dec 02 10:42:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:42:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:43:15 evo-x2 memory-emergency-guard-check[801089]: MEMORY EMERGENCY still active (I/O PSI some avg60=62.76% sustained (max disk busy 95.8%, MemAvailable=37.0% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (91s < 150s, 59s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 10:43:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:43:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:44:18 evo-x2 memory-emergency-guard-check[843483]: MEMORY EMERGENCY IO-TOP (trip #14020, zone 6, 3s sample): system.slice @339MB/s [slice], system.slice/forgejo.service @95MB/s [no pattern], system.slice/llama-vlm-cap-idle.service @67MB/s [no pattern], system.slice/overview.service @47MB/s [no pattern], system.slice/llama-chat-idle.service @43MB/s [no pattern], system.slice/mail-relay-verdicts.service @42MB/s [no pattern]
Dec 02 10:44:18 evo-x2 memory-emergency-guard-check[843483]: MEMORY EMERGENCY IO-PAUSE (trip #14020, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (14 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @339MB/s [slice], system.slice/forgejo.service @95MB/s [no pattern], system.slice/llama-vlm-cap-idle.service @67MB/s [no pattern], system.slice/overview.service @47MB/s [no pattern], system.slice/llama-chat-idle.service @43MB/s [no pattern], system.slice/mail-relay-verdicts.service @42MB/s [no pattern])
Dec 02 10:44:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:44:18 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.412s CPU time over 3.545s wall clock time, 23.5M memory peak, 68K read from disk, 248K written to disk.
Dec 02 10:44:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:45:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:45:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:46:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:46:48 evo-x2 memory-emergency-guard-check[960567]: MEMORY EMERGENCY IO-TOP (trip #14021, zone 6, 3s sample): user.slice @44MB/s [slice], user.slice/user-1000.slice @44MB/s [slice], system.slice @18MB/s [slice], user.slice/user-1000.slice/session-1691.scope @10MB/s [pattern], user.slice/user-1000.slice/session-4136.scope @9MB/s [pattern], user.slice/user-1000.slice/session-4129.scope @8MB/s [pattern]
Dec 02 10:46:48 evo-x2 memory-emergency-guard-check[960567]: MEMORY EMERGENCY IO-PAUSE (trip #14021, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (21 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: user.slice @44MB/s [slice], user.slice/user-1000.slice @44MB/s [slice], system.slice @18MB/s [slice], user.slice/user-1000.slice/session-1691.scope @10MB/s [pattern], user.slice/user-1000.slice/session-4136.scope @9MB/s [pattern], user.slice/user-1000.slice/session-4129.scope @8MB/s [pattern])
Dec 02 10:46:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:46:48 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.648s CPU time over 3.836s wall clock time, 26.2M memory peak, 224K written to disk.
Dec 02 10:47:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:47:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:48:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:48:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:49:19 evo-x2 memory-emergency-guard-check[1056999]: MEMORY EMERGENCY IO-TOP (trip #14022, zone 6, 3s sample): system.slice @243MB/s [slice], system.slice/nix-daemon.service @45MB/s [pattern], system.slice/signoz-migrator-guard-metrics.service @38MB/s [no pattern], system.slice/overview.service @33MB/s [no pattern], system.slice/llama-chat.service @33MB/s [pattern], system.slice/llama-vlm-cap-idle.service @31MB/s [no pattern]
Dec 02 10:49:19 evo-x2 memory-emergency-guard-check[1056999]: MEMORY EMERGENCY IO-PAUSE (trip #14022, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (16 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @243MB/s [slice], system.slice/nix-daemon.service @45MB/s [pattern], system.slice/signoz-migrator-guard-metrics.service @38MB/s [no pattern], system.slice/overview.service @33MB/s [no pattern], system.slice/llama-chat.service @33MB/s [pattern], system.slice/llama-vlm-cap-idle.service @31MB/s [no pattern])
Dec 02 10:49:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:49:20 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.767s CPU time over 4.160s wall clock time, 26M memory peak, 4K read from disk, 232K written to disk.
Dec 02 10:49:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:50:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:50:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:51:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:51:51 evo-x2 memory-emergency-guard-check[1207097]: MEMORY EMERGENCY IO-TOP (trip #14023, zone 6, 3s sample): system.slice @237MB/s [slice], system.slice/system-health-metrics.service @80MB/s [pattern], system.slice/overview.service @79MB/s [no pattern], system.slice/nix-daemon.service @44MB/s [pattern], user.slice @40MB/s [slice], user.slice/user-1000.slice @21MB/s [slice]
Dec 02 10:51:51 evo-x2 memory-emergency-guard-check[1207097]: IO-PAUSE skip: pgid 1189450 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (0 of 5 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (2 groups in this cgroup)
Dec 02 10:52:05 evo-x2 memory-emergency-guard-check[1207097]: MEMORY EMERGENCY IO-PAUSE (trip #14023, zone 6): SIGSTOPped 1 headless driver process group(s) 1199507 [drivers: system.slice/system-health-metrics.service(pgid 1199507, D 4/5) ] — sockets stay SERVING; attribution: system.slice +27143MB, system.slice/overview.service +10804MB, user.slice +7393MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s
Dec 02 10:52:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:52:05 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.544s CPU time over 19.366s wall clock time, 26M memory peak, 15.2M read from disk, 268K written to disk.
Dec 02 10:52:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:52:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:53:22 evo-x2 memory-emergency-guard-check[1277433]: MEMORY EMERGENCY still active (I/O PSI some avg60=48.39% sustained (max disk busy 97.4%, MemAvailable=15.1% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (90s < 150s, 60s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 10:53:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:53:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:53:49 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 341ms CPU time over 3.208s wall clock time, 5.2M memory peak, 2.1M read from disk, 8K written to disk.
Dec 02 10:54:20 evo-x2 memory-emergency-guard-check[1330502]: MEMORY EMERGENCY IO-TOP (trip #14024, zone 6, 3s sample): system.slice @270MB/s [slice], user.slice @100MB/s [slice], user.slice/user-1000.slice @100MB/s [slice], user.slice/user-1000.slice/session-4153.scope @67MB/s [pattern], system.slice/nix-daemon.service @49MB/s [pattern], system.slice/mail-relay-verdicts.service @27MB/s [no pattern]
Dec 02 10:54:20 evo-x2 memory-emergency-guard-check[1330502]: MEMORY EMERGENCY IO-PAUSE (trip #14024, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1796205106), no action this cycle — pressure persists under an already-paused tree (35 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @270MB/s [slice], user.slice @100MB/s [slice], user.slice/user-1000.slice @100MB/s [slice], user.slice/user-1000.slice/session-4153.scope @67MB/s [pattern], system.slice/nix-daemon.service @49MB/s [pattern], system.slice/mail-relay-verdicts.service @27MB/s [no pattern])
Dec 02 10:54:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:54:20 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.516s CPU time over 4.476s wall clock time, 27.9M memory peak, 140K read from disk, 260K written to disk.
Dec 02 10:54:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:55:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:55:19 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 325ms CPU time over 2.892s wall clock time, 4.8M memory peak, 2.3M read from disk, 4K written to disk.
Dec 02 10:55:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:56:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:56:52 evo-x2 memory-emergency-guard-check[1446473]: MEMORY EMERGENCY IO-TOP (trip #14025, zone 6, 3s sample): system.slice @291MB/s [slice], system.slice/system-health-metrics.service @166MB/s [pattern], system.slice/overview.service @49MB/s [no pattern], system.slice/nix-daemon.service @27MB/s [pattern], user.slice @12MB/s [slice], user.slice/user-1000.slice @12MB/s [slice]
Dec 02 10:56:53 evo-x2 memory-emergency-guard-check[1446473]: IO-PAUSE skip: pgid 1429423 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (13 groups in this cgroup)
Dec 02 10:57:24 evo-x2 memory-emergency-guard-check[1446473]: MEMORY EMERGENCY IO-PAUSE (trip #14025, zone 6): SIGSTOPped 8 headless driver process group(s) 1448594 1448607 1448615 1448617 1448619 1448621 1448625 1448629 [drivers: system.slice/system-health-metrics.service(pgid 1448594, D 3/4) system.slice/system-health-metrics.service(pgid 1448607, D 2/4) system.slice/system-health-metrics.service(pgid 1448615, D 2/4) system.slice/system-health-metrics.service(pgid 1448617, D 1/4) system.slice/system-health-metrics.service(pgid 1448619, D 1/4) system.slice/system-health-metrics.service(pgid 1448621, D 3/4) system.slice/system-health-metrics.service(pgid 1448625, D 3/4) system.slice/system-health-metrics.service(pgid 1448629, D 2/4) ] — sockets stay SERVING; attribution: system.slice +26564MB, user.slice +10287MB, user.slice/user-1000.slice +10272MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s; the pause cap (8 groups) is reached, further drivers stay running until a later trip
Dec 02 10:57:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:57:24 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.671s CPU time over 37.941s wall clock time, 25.8M memory peak, 52.4M read from disk, 268K written to disk.
Dec 02 10:57:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:57:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:58:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:58:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:59:25 evo-x2 memory-emergency-guard-check[1568665]: MEMORY EMERGENCY io escalation: 3 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: MEMORY EMERGENCY IO-TOP (trip #14026, zone 6, 3s sample): system.slice @68MB/s [slice], user.slice/user-1000.slice @64MB/s [slice], user.slice @64MB/s [slice], system.slice/nix-daemon.service @45MB/s [pattern], user.slice/user-1000.slice/user@1000.service @24MB/s [no pattern], user.slice/user-1000.slice/session-4136.scope @18MB/s [pattern]
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 2288 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 747672 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 1028233 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 1036844 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 1171478 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 1218370 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 1237040 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 1498589 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 1554528 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 1558798 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 1558944 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 1573574 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 1574088 in system.slice/nix-daemon.service was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (15 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 783256 in user.slice/user-1000.slice/session-4136.scope was not I/O-stalled in the trip sample (0 of 3 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (3 groups in this cgroup)
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 783305 in user.slice/user-1000.slice/session-4136.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: IO-PAUSE skip: pgid 1153038 in user.slice/user-1000.slice/session-4136.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 10:59:30 evo-x2 memory-emergency-guard-check[1568665]: MEMORY EMERGENCY IO-PAUSE (trip #14026, zone 6): SIGSTOPped 2 headless driver process group(s) 1507204 1563734 [drivers: system.slice/nix-daemon.service(pgid 1507204, D 1/3) system.slice/nix-daemon.service(pgid 1563734, D 1/3) ] — sockets stay SERVING; attribution: system.slice +21494MB, system.slice/overview.service +7246MB, user.slice +6949MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s
Dec 02 10:59:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 10:59:30 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 1.847s CPU time over 6.173s wall clock time, 25.4M memory peak, 96K read from disk, 352K written to disk.
Dec 02 10:59:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:00:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:00:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:01:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:01:56 evo-x2 memory-emergency-guard-check[1700600]: MEMORY EMERGENCY io escalation: 4 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 02 11:02:01 evo-x2 memory-emergency-guard-check[1700600]: MEMORY EMERGENCY IO-TOP (trip #14027, zone 6, 3s sample): system.slice @273MB/s [slice], system.slice/system-health-metrics.service @208MB/s [pattern], system.slice/nix-daemon.service @35MB/s [pattern], user.slice @23MB/s [slice], user.slice/user-1000.slice @23MB/s [slice], system.slice/cvagent.service @7MB/s [no pattern]
Dec 02 11:02:01 evo-x2 memory-emergency-guard-check[1700600]: IO-PAUSE skip: pgid 1674518 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (5 groups in this cgroup)
Dec 02 11:02:01 evo-x2 memory-emergency-guard-check[1700600]: IO-PAUSE skip: pgid 1686380 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (5 groups in this cgroup)
Dec 02 11:02:01 evo-x2 memory-emergency-guard-check[1700600]: IO-PAUSE skip: pgid 1686397 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (5 groups in this cgroup)
Dec 02 11:02:06 evo-x2 memory-emergency-guard-check[1700600]: MEMORY EMERGENCY IO-PAUSE (trip #14027, zone 6): SIGSTOPped 2 headless driver process group(s) 1686367 1686370 [drivers: system.slice/system-health-metrics.service(pgid 1686367, D 1/4) system.slice/system-health-metrics.service(pgid 1686370, D 3/4) ] — sockets stay SERVING; attribution: system.slice +17828MB, user.slice +10508MB, user.slice/user-1000.slice +10500MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s
Dec 02 11:02:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:02:06 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.307s CPU time over 11.804s wall clock time, 23.5M memory peak, 24.4M read from disk, 328K written to disk.
Dec 02 11:02:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:02:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:03:25 evo-x2 memory-emergency-guard-check[1760782]: MEMORY EMERGENCY still active (I/O PSI some avg60=40.89% sustained (max disk busy 99.5%, MemAvailable=23.4% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (90s < 150s, 60s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 11:03:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:03:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:04:25 evo-x2 memory-emergency-guard-check[1792200]: MEMORY EMERGENCY io escalation: 5 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 02 11:04:28 evo-x2 memory-emergency-guard-check[1792200]: MEMORY EMERGENCY IO-TOP (trip #14028, zone 6, 3s sample): system.slice @342MB/s [slice], system.slice/signoz-migrator-guard-metrics.service @165MB/s [no pattern], system.slice/overview.service @64MB/s [no pattern], system.slice/system-paperless.slice/paperless-task-queue.service @9MB/s [no pattern], system.slice/system-paperless.slice @9MB/s [slice], system.slice/clickhouse.service @8MB/s [no pattern]
Dec 02 11:04:28 evo-x2 memory-emergency-guard-check[1792200]: MEMORY EMERGENCY IO-PAUSE (trip #14028, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1796205106), no action this cycle — pressure persists under an already-paused tree (19 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @342MB/s [slice], system.slice/signoz-migrator-guard-metrics.service @165MB/s [no pattern], system.slice/overview.service @64MB/s [no pattern], system.slice/system-paperless.slice/paperless-task-queue.service @9MB/s [no pattern], system.slice/system-paperless.slice @9MB/s [slice], system.slice/clickhouse.service @8MB/s [no pattern])
Dec 02 11:04:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:04:29 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.378s CPU time over 3.797s wall clock time, 25M memory peak, 248K written to disk.
Dec 02 11:04:55 evo-x2 memory-emergency-guard-check[1815191]: MEMORY EMERGENCY io drained (io PSI some avg60=37.06% < 40%) — churn units re-armed (re-arm #631)
Dec 02 11:04:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:05:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:05:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:06:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:06:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:07:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:07:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:08:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:08:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:09:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:09:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:10:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:11:07 evo-x2 memory-emergency-guard-check[2218185]: MEMORY EMERGENCY io escalation: 6 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 02 11:11:11 evo-x2 memory-emergency-guard-check[2218185]: MEMORY EMERGENCY IO-TOP (trip #14029, zone 6, 3s sample): system.slice @195MB/s [slice], system.slice/overview.service @81MB/s [no pattern], system.slice/system-health-metrics.service @54MB/s [pattern], system.slice/forgejo-runner-evo\x2dx2.service @23MB/s [no pattern], system.slice/nix-daemon.service @21MB/s [pattern], user.slice/user-1000.slice @11MB/s [slice]
Dec 02 11:11:12 evo-x2 memory-emergency-guard-check[2218185]: IO-PAUSE skip: pgid 2147185 in system.slice/system-health-metrics.service was not I/O-stalled in the trip sample (0 of 4 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (2 groups in this cgroup)
Dec 02 11:11:12 evo-x2 memory-emergency-guard-check[2218185]: MEMORY EMERGENCY IO-PAUSE (trip #14029, zone 6): SIGSTOPped 1 headless driver process group(s) 2191023 [drivers: system.slice/system-health-metrics.service(pgid 2191023, D 1/4) ] — sockets stay SERVING; attribution: system.slice +79323MB, system.slice/overview.service +24253MB, user.slice +7017MB; auto-resume at io PSI avg60 < 20% sustained 600s, hard cap 3600s
Dec 02 11:11:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:11:12 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.155s CPU time over 5.795s wall clock time, 25.5M memory peak, 352K read from disk, 416K written to disk.
Dec 02 11:11:37 evo-x2 memory-emergency-guard-check[2250466]: GUARD CHURN-REARM HELD: io PSI some avg60=39.44% is under the 40% bar but the churn units were stopped 30s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 11:11:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:12:07 evo-x2 memory-emergency-guard-check[2281409]: GUARD CHURN-REARM HELD: io PSI some avg60=34.82% is under the 40% bar but the churn units were stopped 60s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 11:12:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:12:38 evo-x2 memory-emergency-guard-check[2298493]: GUARD CHURN-REARM HELD: io PSI some avg60=27.61% is under the 40% bar but the churn units were stopped 90s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 11:12:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:13:07 evo-x2 memory-emergency-guard-check[2325603]: GUARD CHURN-REARM HELD: io PSI some avg60=18.31% is under the 40% bar but the churn units were stopped 120s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 11:13:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:13:37 evo-x2 memory-emergency-guard-check[2343602]: MEMORY EMERGENCY io drained (io PSI some avg60=27.33% < 40%) — churn units re-armed (re-arm #632)
Dec 02 11:13:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:14:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:14:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:15:08 evo-x2 memory-emergency-guard-check[2444467]: MEMORY EMERGENCY io escalation: 7 zone-6 trips with driver trees already paused — the writer is outside the pausable set, stopping churn units (sockets stay SERVING)
Dec 02 11:15:12 evo-x2 memory-emergency-guard-check[2451495]: sort: fflush failed: 'standard output': Broken pipe
Dec 02 11:15:12 evo-x2 memory-emergency-guard-check[2451495]: sort: write error
Dec 02 11:15:12 evo-x2 memory-emergency-guard-check[2444467]: MEMORY EMERGENCY IO-TOP (trip #14030, zone 6, 3s sample): system.slice @296MB/s [slice], user.slice @133MB/s [slice], user.slice/user-1000.slice @128MB/s [slice], user.slice/user-1000.slice/session-4137.scope @83MB/s [pattern], system.slice/nix-daemon.service @57MB/s [pattern], system.slice/clickhouse.service @50MB/s [no pattern]
Dec 02 11:15:12 evo-x2 memory-emergency-guard-check[2444467]: IO-PAUSE skip: pgid 796535 in user.slice/user-1000.slice/session-4137.scope was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (5 groups in this cgroup)
Dec 02 11:15:12 evo-x2 memory-emergency-guard-check[2444467]: IO-PAUSE skip: pgid 796577 in user.slice/user-1000.slice/session-4137.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 11:15:12 evo-x2 memory-emergency-guard-check[2444467]: IO-PAUSE skip: pgid 1986926 in user.slice/user-1000.slice/session-4137.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 11:15:12 evo-x2 memory-emergency-guard-check[2444467]: IO-PAUSE skip: pgid 2000665 in user.slice/user-1000.slice/session-4137.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 11:15:12 evo-x2 memory-emergency-guard-check[2444467]: IO-PAUSE skip: pgid 2285935 in user.slice/user-1000.slice/session-4137.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 11:15:12 evo-x2 memory-emergency-guard-check[2444467]: MEMORY EMERGENCY IO-PAUSE (trip #14030, zone 6): NO new tree matched (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — existing pause kept (epoch 1796205106), no action this cycle — pressure persists under an already-paused tree (4 matching process group(s) hold a controlling TTY, owner-interactive work is never pausable; movers: system.slice @296MB/s [slice], user.slice @133MB/s [slice], user.slice/user-1000.slice @128MB/s [slice], user.slice/user-1000.slice/session-4137.scope @83MB/s [pattern], system.slice/nix-daemon.service @57MB/s [pattern], system.slice/clickhouse.service @50MB/s [no pattern])
Dec 02 11:15:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:15:12 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.693s CPU time over 4.769s wall clock time, 25.8M memory peak, 512K read from disk, 256K written to disk.
Dec 02 11:15:38 evo-x2 memory-emergency-guard-check[2489680]: GUARD CHURN-REARM HELD: io PSI some avg60=33.99% is under the 40% bar but the churn units were stopped 31s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 11:15:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:16:08 evo-x2 memory-emergency-guard-check[2540778]: GUARD CHURN-REARM HELD: io PSI some avg60=25.43% is under the 40% bar but the churn units were stopped 60s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 11:16:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:16:38 evo-x2 memory-emergency-guard-check[2567704]: GUARD CHURN-REARM HELD: io PSI some avg60=19.40% is under the 40% bar but the churn units were stopped 91s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 11:16:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:17:08 evo-x2 memory-emergency-guard-check[2588739]: GUARD CHURN-REARM HELD: io PSI some avg60=14.91% is under the 40% bar but the churn units were stopped 121s ago (minimum 150s): the stop holds for one IO action cooldown
Dec 02 11:17:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:17:38 evo-x2 memory-emergency-guard-check[2615113]: MEMORY EMERGENCY io drained (io PSI some avg60=12.84% < 40%) — churn units re-armed (re-arm #633)
Dec 02 11:17:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:18:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:18:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:19:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:19:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:20:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:20:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:21:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:21:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:22:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:22:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:23:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:23:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:24:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:24:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:25:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:25:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:26:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:26:43 evo-x2 memory-emergency-guard-check[3031587]: MEMORY EMERGENCY IO-RESUME: SIGCONTinued 2 paused driver process group(s) — io PSI some avg60=3.96% < 20% sustained 600s
Dec 02 11:26:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:27:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:27:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:28:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:28:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:29:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:29:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:30:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:30:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:31:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:31:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:32:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:32:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:33:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:33:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:34:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:34:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:35:15 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:35:45 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:36:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:36:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:37:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:37:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:38:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:38:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:39:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:39:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:40:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:40:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:41:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:41:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:42:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:42:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:43:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:43:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:44:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:44:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:45:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:45:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:46:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:46:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:47:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:47:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:48:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:48:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:49:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:49:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:50:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:50:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:51:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:51:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:52:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:52:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:53:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:53:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:54:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:54:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:55:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:55:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:56:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:56:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:57:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:57:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:58:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:58:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:59:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 11:59:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:00:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:00:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:01:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:01:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:02:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:02:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:03:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:03:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:04:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:04:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:05:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:05:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:06:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:06:56 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:07:26 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:07:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:08:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:08:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:09:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:09:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:10:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:10:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:11:01 evo-x2 btrfs-gc-admission[54814]: REFUSE: nix-build-cleanup — memory-emergency-guard tripped 55 min ago (window 60 min).
Dec 02 12:11:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:11:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:12:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:12:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:13:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:13:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:14:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:14:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:15:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:15:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:16:27 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:16:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:17:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:17:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:18:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:18:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:19:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:19:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:20:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:20:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:21:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:21:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:22:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:22:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:23:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:23:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:24:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:25:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:25:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:25:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:26:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:26:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:27:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:28:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:28:29 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:29:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:29:07 evo-x2 systemnix-deploy-tail[602649]:   OK (no guard trips in the last 60 min: the last one was 4220s ago, read from /var/lib/memory-emergency-guard/last-trip)
Dec 02 12:29:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:30:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:30:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:31:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:31:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:32:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:32:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:33:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:33:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:34:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:34:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:35:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:35:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:36:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:36:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:37:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:37:31 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:38:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:38:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:39:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:39:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:40:03 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:40:33 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:41:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:41:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:42:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:42:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:43:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:43:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:44:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:44:36 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:45:06 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:45:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:46:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:46:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:47:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:47:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:48:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:48:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:49:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:49:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:50:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:50:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:51:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:51:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:52:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:52:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:53:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:53:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:54:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:54:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:55:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:55:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:56:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:56:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:57:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:57:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:58:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:58:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:59:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 12:59:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:00:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:00:38 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:01:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:01:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:02:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:02:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:03:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:03:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:04:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:04:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:05:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:05:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:06:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:06:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:07:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:07:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:08:11 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:08:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:09:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:09:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:10:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:10:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:11:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:11:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:12:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:12:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:13:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:13:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:14:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:14:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:15:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:15:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:16:12 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:16:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:17:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:17:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:18:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:18:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:19:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:19:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:20:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:20:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:21:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:21:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:22:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:22:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:23:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:23:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:24:14 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:24:44 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:25:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:25:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:26:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:26:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:27:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:27:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:28:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:28:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:29:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:29:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:30:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:30:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:31:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:31:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:32:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:32:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:33:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:33:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:34:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:34:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:35:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:35:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:36:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:36:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:37:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:37:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:38:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:38:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:39:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:39:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:40:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:40:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:41:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:41:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:42:23 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:42:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:43:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:43:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:44:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:44:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:45:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:45:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:46:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:46:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:47:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:47:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:48:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:48:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:49:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:49:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:50:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:50:57 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:51:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:51:58 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:52:28 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:52:59 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:53:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:54:00 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:54:30 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:55:01 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:55:32 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:56:05 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:56:35 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:57:07 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:57:37 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:58:08 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:58:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:59:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 13:59:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:00:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:00:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:01:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:01:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:02:09 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:02:39 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:03:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:03:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:04:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:04:40 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:05:10 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:05:41 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:06:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:06:43 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:07:13 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:07:42 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:08:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:08:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:09:16 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:09:46 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:10:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:10:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:11:21 evo-x2 memory-emergency-guard-check[3309640]: MEMORY EMERGENCY IO-TOP (trip #14031, zone 6, 3s sample): system.slice @3MB/s [slice], system.slice/openseo.service @1MB/s [no pattern], system.slice/dnsblockd.service @1MB/s [no pattern], system.slice/overview.service @0MB/s [no pattern], user.slice/user-1000.slice @0MB/s [slice], user.slice @0MB/s [slice]
Dec 02 14:11:21 evo-x2 memory-emergency-guard-check[3309640]: MEMORY EMERGENCY IO-PAUSE (trip #14031, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (5 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @3MB/s [slice], system.slice/openseo.service @1MB/s [no pattern], system.slice/dnsblockd.service @1MB/s [no pattern], system.slice/overview.service @0MB/s [no pattern], user.slice/user-1000.slice @0MB/s [slice], user.slice @0MB/s [slice])
Dec 02 14:11:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:11:21 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.339s CPU time over 3.682s wall clock time, 27.4M memory peak, 36K read from disk, 224K written to disk.
Dec 02 14:11:47 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:12:17 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:12:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:13:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:13:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:14:21 evo-x2 memory-emergency-guard-check[3474039]: MEMORY EMERGENCY IO-TOP (trip #14032, zone 6, 3s sample): system.slice @243MB/s [slice], system.slice/niri-health-metrics.service @58MB/s [no pattern], user.slice @57MB/s [slice], user.slice/user-1000.slice @57MB/s [slice], system.slice/btrfs-balance-watch.service @55MB/s [no pattern], user.slice/user-1000.slice/session-3241.scope @48MB/s [pattern]
Dec 02 14:14:21 evo-x2 memory-emergency-guard-check[3474039]: MEMORY EMERGENCY IO-PAUSE (trip #14032, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (49 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @243MB/s [slice], system.slice/niri-health-metrics.service @58MB/s [no pattern], user.slice @57MB/s [slice], user.slice/user-1000.slice @57MB/s [slice], system.slice/btrfs-balance-watch.service @55MB/s [no pattern], user.slice/user-1000.slice/session-3241.scope @48MB/s [pattern])
Dec 02 14:14:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:14:21 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.613s CPU time over 3.657s wall clock time, 25.2M memory peak, 128K read from disk, 216K written to disk.
Dec 02 14:14:48 evo-x2 memory-emergency-guard-check[3511902]: MEMORY EMERGENCY still active (I/O PSI some avg60=55.95% sustained (max disk busy 99.2%, MemAvailable=32.1% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 14:14:48 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:15:18 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:15:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:16:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:16:53 evo-x2 memory-emergency-guard-check[3617783]: MEMORY EMERGENCY IO-TOP (trip #14033, zone 6, 3s sample): system.slice @26MB/s [slice], user.slice/user-1000.slice @10MB/s [slice], user.slice @10MB/s [slice], system.slice/openseo.service @4MB/s [no pattern], system.slice/systemd-journald.service @3MB/s [no pattern], system.slice/projects-management-automation.service @3MB/s [no pattern]
Dec 02 14:16:53 evo-x2 memory-emergency-guard-check[3617783]: MEMORY EMERGENCY IO-PAUSE (trip #14033, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (20 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @26MB/s [slice], user.slice/user-1000.slice @10MB/s [slice], user.slice @10MB/s [slice], system.slice/openseo.service @4MB/s [no pattern], system.slice/systemd-journald.service @3MB/s [no pattern], system.slice/projects-management-automation.service @3MB/s [no pattern])
Dec 02 14:16:53 evo-x2 memory-emergency-guard-check[3617783]: MEMORY EMERGENCY SEV1 IO-PAUSE DISARMED (trip #14033, zone 6): 3 consecutive zone-6 trips matched NO pausable tree (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — the IO-PAUSE action is structurally disarmed; extend ioPause.cgroupPatterns to the attributed writer
Dec 02 14:16:53 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:16:53 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.517s CPU time over 4.017s wall clock time, 26.5M memory peak, 4K read from disk, 216K written to disk.
Dec 02 14:16:56 evo-x2 systemd[1582]: Started [systemd-run] /nix/store/a1aclwsp1h91yrha9m2m1y3iisb532si-libnotify-0.8.9/bin/notify-send -u normal -t 30000 "SEV1: IO-PAUSE DISARMED" "memory-emergency-guard zone-6 IO-PAUSE matched NO pausable tree 3 trips in a row — the storm writer is outside every ioPause.cgroupPattern and the guard CANNOT shed IO. Extend the patterns to the attributed writer (journalctl -u memory-emergency-guard | grep 'IO-PAUSE').".
Dec 02 14:17:19 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:17:25 evo-x2 gatus[84110]: 2026/12/02 14:17:25 [watchdog.handleAlertsToTrigger] Sending initial discord alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 02 14:17:25 evo-x2 gatus[84110]: 2026/12/02 14:17:25 [watchdog.handleAlertsToTrigger] Sending initial custom alert because alert for endpoint=Memory Emergency Guard with description='Memory emergency guard TRIPPED (or the guard died): the machine entered a pre-freeze zone (low MemAvailable, near-full zram, PSI refault thrash, episodic memory stall, or sustained I/O stall with disk-busy corroboration) and FastFlowLM + its activation socket + the resumable I/O churn units (btrbk/balance/scrub) were force-stopped. The socket auto-restores once memory recovers AND sustained io PSI drains below the restore bar (restoreIoSomeAvg60ThresholdPercent, 20); until then LLM clients get connection-refused by design. If memory_emergency_guard_churn_mode is 1 this alert is SUPPRESSED (see 'Memory Guard Trip Churn'). Check: journalctl -u memory-emergency-guard -n 30, memory_emergency_guard_{avail,zram_fill,psi_some_avg10,io_psi_some_avg60}_percent in the textfile collector, what is holding RAM (ps aux --sort=-%mem | head)' has been TRIGGERED
Dec 02 14:17:49 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:18:20 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:18:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:19:24 evo-x2 memory-emergency-guard-check[3781975]: MEMORY EMERGENCY IO-TOP (trip #14034, zone 6, 3s sample): system.slice @161MB/s [slice], system.slice/overview.service @68MB/s [no pattern], user.slice/user-1000.slice @19MB/s [slice], user.slice @19MB/s [slice], user.slice/user-1000.slice/session-2151.scope @10MB/s [pattern], system.slice/systemd-journald.service @5MB/s [no pattern]
Dec 02 14:19:24 evo-x2 memory-emergency-guard-check[3781975]: MEMORY EMERGENCY IO-PAUSE (trip #14034, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (38 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @161MB/s [slice], system.slice/overview.service @68MB/s [no pattern], user.slice/user-1000.slice @19MB/s [slice], user.slice @19MB/s [slice], user.slice/user-1000.slice/session-2151.scope @10MB/s [pattern], system.slice/systemd-journald.service @5MB/s [no pattern])
Dec 02 14:19:24 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:19:24 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.717s CPU time over 3.962s wall clock time, 26.3M memory peak, 196K written to disk.
Dec 02 14:19:50 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:20:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:20:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:21:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:21:54 evo-x2 memory-emergency-guard-check[3891145]: MEMORY EMERGENCY IO-TOP (trip #14035, zone 6, 3s sample): user.slice @103MB/s [slice], user.slice/user-975.slice/user@975.service @83MB/s [no pattern], user.slice/user-975.slice @83MB/s [slice], user.slice/user-1000.slice @20MB/s [slice], system.slice @11MB/s [slice], user.slice/user-1000.slice/session-3241.scope @7MB/s [pattern]
Dec 02 14:21:54 evo-x2 memory-emergency-guard-check[3891145]: MEMORY EMERGENCY IO-PAUSE (trip #14035, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (17 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: user.slice @103MB/s [slice], user.slice/user-975.slice/user@975.service @83MB/s [no pattern], user.slice/user-975.slice @83MB/s [slice], user.slice/user-1000.slice @20MB/s [slice], system.slice @11MB/s [slice], user.slice/user-1000.slice/session-3241.scope @7MB/s [pattern])
Dec 02 14:21:54 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:21:54 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.739s CPU time over 3.825s wall clock time, 26.6M memory peak, 264K written to disk.
Dec 02 14:22:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:22:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:23:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:23:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:24:25 evo-x2 memory-emergency-guard-check[4024376]: MEMORY EMERGENCY IO-TOP (trip #14036, zone 6, 3s sample): system.slice @443MB/s [slice], system.slice/llama-chat-idle.service @135MB/s [no pattern], system.slice/llama-vlm-cap-idle.service @127MB/s [no pattern], system.slice/overview.service @109MB/s [no pattern], system.slice/systemd-journald.service @6MB/s [no pattern], system.slice/clickhouse.service @4MB/s [no pattern]
Dec 02 14:24:25 evo-x2 memory-emergency-guard-check[4024376]: MEMORY EMERGENCY IO-PAUSE (trip #14036, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (18 pattern cgroup(s) move data but none is a driver (below 8MB/s or 25% of the top mover); movers: system.slice @443MB/s [slice], system.slice/llama-chat-idle.service @135MB/s [no pattern], system.slice/llama-vlm-cap-idle.service @127MB/s [no pattern], system.slice/overview.service @109MB/s [no pattern], system.slice/systemd-journald.service @6MB/s [no pattern], system.slice/clickhouse.service @4MB/s [no pattern])
Dec 02 14:24:25 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:24:25 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.879s CPU time over 3.966s wall clock time, 26.6M memory peak, 48K read from disk, 216K written to disk.
Dec 02 14:24:51 evo-x2 memory-emergency-guard-check[4051783]: MEMORY EMERGENCY still active (I/O PSI some avg60=72.16% sustained (max disk busy 99.8%, MemAvailable=30.9% — the crash #3 class: stacked full-disk readers livelocking the scheduler while memory looks healthy)) but action cooldown active (30s < 150s, 120s remaining; last trip zone=6) — persistent pressure, NOT a new action: the trip already acted, this line is the guard's heartbeat
Dec 02 14:24:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:25:21 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:25:51 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:26:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4140826]: sort: fflush failed: 'standard output': Broken pipe
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4140826]: sort: write error
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4133578]: MEMORY EMERGENCY IO-TOP (trip #14037, zone 6, 3s sample): user.slice/user-1000.slice @43MB/s [slice], user.slice @43MB/s [slice], user.slice/user-1000.slice/session-3241.scope @20MB/s [pattern], user.slice/user-1000.slice/user@1000.service @18MB/s [no pattern], system.slice @5MB/s [slice], system.slice/clickhouse.service @3MB/s [no pattern]
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4133578]: IO-PAUSE skip: pgid 2015583 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (12 groups in this cgroup)
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4133578]: IO-PAUSE skip: pgid 2015601 in user.slice/user-1000.slice/session-3241.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4133578]: IO-PAUSE skip: pgid 2020730 in user.slice/user-1000.slice/session-3241.scope holds a controlling TTY — owner-interactive work is never pausable
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4133578]: IO-PAUSE skip: pgid 3658435 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (1 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (12 groups in this cgroup)
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4133578]: IO-PAUSE skip: pgid 1987038 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (12 groups in this cgroup)
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4133578]: IO-PAUSE skip: pgid 3963129 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (12 groups in this cgroup)
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4133578]: IO-PAUSE skip: pgid 4023964 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (12 groups in this cgroup)
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4133578]: IO-PAUSE skip: pgid 4023965 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (12 groups in this cgroup)
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4133578]: IO-PAUSE skip: pgid 4060284 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (12 groups in this cgroup)
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4133578]: IO-PAUSE skip: pgid 4138488 in user.slice/user-1000.slice/session-3241.scope was not I/O-stalled in the trip sample (0 of 6 passes with a thread in D state): beside other process groups only a group that is itself I/O-stalled is pausable (12 groups in this cgroup)
Dec 02 14:26:55 evo-x2 memory-emergency-guard-check[4133578]: MEMORY EMERGENCY IO-PAUSE (trip #14037, zone 6): NO eligible headless tree matched the attribution (patterns: nix-daemon.service tq-agent-pool.service session- monitor365-server.service app.slice/run- llama-chat.service llama-vlm-cap.service system-health-metrics.service crm-server.service inboxclean-web.service) — pressure persists but nothing pausable (2 matching process group(s) hold a controlling TTY, owner-interactive work is never pausable; movers: user.slice/user-1000.slice @43MB/s [slice], user.slice @43MB/s [slice], user.slice/user-1000.slice/session-3241.scope @20MB/s [pattern], user.slice/user-1000.slice/user@1000.service @18MB/s [no pattern], system.slice @5MB/s [slice], system.slice/clickhouse.service @3MB/s [no pattern])
Dec 02 14:26:55 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:26:55 evo-x2 systemd[1]: memory-emergency-guard.service: Consumed 2.608s CPU time over 3.756s wall clock time, 29.8M memory peak, 4K read from disk, 152K written to disk.
Dec 02 14:27:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:27:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:28:22 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
Dec 02 14:28:52 evo-x2 systemd[1]: memory-emergency-guard.service: Deactivated successfully.
```

## THERMAL THROTTLE lines

```
Dec 01 03:59:56 evo-x2 thermal-pstate-guard-check[112864]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 01 04:05:59 evo-x2 thermal-pstate-guard-check[309141]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=62C(hi:95/lo:80)
Dec 01 04:06:19 evo-x2 thermal-pstate-guard-check[321797]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 04:12:55 evo-x2 thermal-pstate-guard-check[701996]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=71C(hi:95/lo:80)
Dec 01 04:13:15 evo-x2 thermal-pstate-guard-check[717561]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 01 04:21:05 evo-x2 thermal-pstate-guard-check[1003897]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=63C(hi:95/lo:80)
Dec 01 04:21:25 evo-x2 thermal-pstate-guard-check[1019476]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 04:28:50 evo-x2 thermal-pstate-guard-check[1256012]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=52C(hi:95/lo:80)
Dec 01 04:30:31 evo-x2 thermal-pstate-guard-check[1332878]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 04:37:59 evo-x2 thermal-pstate-guard-check[1581260]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=55C(hi:95/lo:80)
Dec 01 04:38:29 evo-x2 thermal-pstate-guard-check[1614897]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 04:45:55 evo-x2 thermal-pstate-guard-check[1796375]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=56C(hi:95/lo:80)
Dec 01 04:46:15 evo-x2 thermal-pstate-guard-check[1805012]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 04:57:12 evo-x2 thermal-pstate-guard-check[2360164]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=56C(hi:95/lo:80)
Dec 01 04:58:03 evo-x2 thermal-pstate-guard-check[2374291]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 01 05:05:40 evo-x2 thermal-pstate-guard-check[2607889]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=61C(hi:95/lo:80)
Dec 01 05:06:00 evo-x2 thermal-pstate-guard-check[2613500]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 05:12:11 evo-x2 thermal-pstate-guard-check[2769967]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=59C(hi:95/lo:80)
Dec 01 05:12:30 evo-x2 thermal-pstate-guard-check[2776404]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 05:18:32 evo-x2 thermal-pstate-guard-check[2976725]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=61C(hi:95/lo:80)
Dec 01 05:18:51 evo-x2 thermal-pstate-guard-check[2985529]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 05:24:52 evo-x2 thermal-pstate-guard-check[3152692]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=60C(hi:95/lo:80)
Dec 01 05:25:12 evo-x2 thermal-pstate-guard-check[3165003]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 05:42:16 evo-x2 thermal-pstate-guard-check[4174946]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=58C(hi:95/lo:80)
Dec 01 05:42:36 evo-x2 thermal-pstate-guard-check[4183072]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 01 05:48:43 evo-x2 thermal-pstate-guard-check[252900]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=67C(hi:95/lo:80)
Dec 01 05:51:25 evo-x2 thermal-pstate-guard-check[401131]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 05:59:38 evo-x2 thermal-pstate-guard-check[683305]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=65C(hi:95/lo:80)
Dec 01 05:59:58 evo-x2 thermal-pstate-guard-check[689797]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 01 06:06:02 evo-x2 thermal-pstate-guard-check[873861]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=63C(hi:95/lo:80)
Dec 01 06:06:22 evo-x2 thermal-pstate-guard-check[886514]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 06:14:17 evo-x2 thermal-pstate-guard-check[1167820]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=56C(hi:95/lo:80)
Dec 01 06:15:08 evo-x2 thermal-pstate-guard-check[1238323]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 01 06:21:12 evo-x2 thermal-pstate-guard-check[1485008]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=64C(hi:95/lo:80)
Dec 01 06:21:32 evo-x2 thermal-pstate-guard-check[1503625]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 06:27:35 evo-x2 thermal-pstate-guard-check[1663283]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=61C(hi:95/lo:80)
Dec 01 06:29:05 evo-x2 thermal-pstate-guard-check[1692715]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 06:35:59 evo-x2 thermal-pstate-guard-check[1946673]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=69C(hi:95/lo:80)
Dec 01 06:36:19 evo-x2 thermal-pstate-guard-check[1956855]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 06:42:32 evo-x2 thermal-pstate-guard-check[2149936]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=59C(hi:95/lo:80)
Dec 01 06:44:43 evo-x2 thermal-pstate-guard-check[2198689]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 01 06:51:16 evo-x2 thermal-pstate-guard-check[2483699]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=68C(hi:95/lo:80)
Dec 01 06:51:36 evo-x2 thermal-pstate-guard-check[2498326]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 06:57:50 evo-x2 thermal-pstate-guard-check[2725957]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=48C(hi:95/lo:80)
Dec 01 07:00:33 evo-x2 thermal-pstate-guard-check[2778320]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 07:07:19 evo-x2 thermal-pstate-guard-check[2997263]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=64C(hi:95/lo:80)
Dec 01 07:07:39 evo-x2 thermal-pstate-guard-check[3022430]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 07:13:45 evo-x2 thermal-pstate-guard-check[3281028]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=61C(hi:95/lo:80)
Dec 01 07:14:04 evo-x2 thermal-pstate-guard-check[3289918]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 07:21:11 evo-x2 thermal-pstate-guard-check[3494690]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=55C(hi:95/lo:80)
Dec 01 07:21:31 evo-x2 thermal-pstate-guard-check[3511203]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 07:27:56 evo-x2 thermal-pstate-guard-check[3728458]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=54C(hi:95/lo:80)
Dec 01 07:29:21 evo-x2 thermal-pstate-guard-check[3762784]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 07:35:52 evo-x2 thermal-pstate-guard-check[4007129]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=53C(hi:95/lo:80)
Dec 01 07:36:12 evo-x2 thermal-pstate-guard-check[4016219]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 07:42:33 evo-x2 thermal-pstate-guard-check[118203]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=57C(hi:95/lo:80)
Dec 01 07:45:39 evo-x2 thermal-pstate-guard-check[187183]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 07:53:14 evo-x2 thermal-pstate-guard-check[452299]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=70C(hi:95/lo:80)
Dec 01 07:53:34 evo-x2 thermal-pstate-guard-check[489595]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 08:00:37 evo-x2 thermal-pstate-guard-check[1307954]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=76C(hi:95/lo:80)
Dec 01 08:00:57 evo-x2 thermal-pstate-guard-check[1359888]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 01 08:07:18 evo-x2 thermal-pstate-guard-check[2150531]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=74C(hi:95/lo:80)
Dec 01 08:07:38 evo-x2 thermal-pstate-guard-check[2209530]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 01 08:16:43 evo-x2 thermal-pstate-guard-check[3135756]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=53C(hi:95/lo:80)
Dec 01 08:18:09 evo-x2 thermal-pstate-guard-check[3211573]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 01 08:26:26 evo-x2 thermal-pstate-guard-check[3361266]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=52C(hi:95/lo:80)
Dec 01 08:30:55 evo-x2 thermal-pstate-guard-check[3452505]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 01 08:37:55 evo-x2 thermal-pstate-guard-check[3672307]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=55C(hi:95/lo:80)
Dec 01 08:38:25 evo-x2 thermal-pstate-guard-check[3696687]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 08:44:37 evo-x2 thermal-pstate-guard-check[3921493]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=52C(hi:95/lo:80)
Dec 01 08:45:37 evo-x2 thermal-pstate-guard-check[3950919]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 01 08:53:13 evo-x2 thermal-pstate-guard-check[62992]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=66C(hi:95/lo:80)
Dec 01 08:53:33 evo-x2 thermal-pstate-guard-check[76947]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 09:01:42 evo-x2 thermal-pstate-guard-check[404713]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=63C(hi:95/lo:80)
Dec 01 09:02:02 evo-x2 thermal-pstate-guard-check[413515]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 09:08:07 evo-x2 thermal-pstate-guard-check[665529]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=76C(hi:95/lo:80)
Dec 01 09:08:27 evo-x2 thermal-pstate-guard-check[677317]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 01 09:20:10 evo-x2 thermal-pstate-guard-check[1348631]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=68C(hi:95/lo:80)
Dec 01 09:20:30 evo-x2 thermal-pstate-guard-check[1366579]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 09:26:40 evo-x2 thermal-pstate-guard-check[1582154]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=63C(hi:95/lo:80)
Dec 01 09:26:59 evo-x2 thermal-pstate-guard-check[1592882]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 09:33:13 evo-x2 thermal-pstate-guard-check[1834570]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=62C(hi:95/lo:80)
Dec 01 09:33:33 evo-x2 thermal-pstate-guard-check[1843367]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 09:39:42 evo-x2 thermal-pstate-guard-check[2066062]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=60C(hi:95/lo:80)
Dec 01 09:40:03 evo-x2 thermal-pstate-guard-check[2076394]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 09:49:46 evo-x2 thermal-pstate-guard-check[2410320]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=80C(hi:95/lo:80)
Dec 01 09:50:06 evo-x2 thermal-pstate-guard-check[2439749]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 01 09:56:13 evo-x2 thermal-pstate-guard-check[2669486]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=55C(hi:95/lo:80)
Dec 01 09:56:33 evo-x2 thermal-pstate-guard-check[2689663]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 10:04:33 evo-x2 thermal-pstate-guard-check[2915742]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=54C(hi:95/lo:80)
Dec 01 10:04:53 evo-x2 thermal-pstate-guard-check[2919487]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 10:11:05 evo-x2 thermal-pstate-guard-check[3047699]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=56C(hi:95/lo:80)
Dec 01 10:11:35 evo-x2 thermal-pstate-guard-check[3064750]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 01 10:21:33 evo-x2 thermal-pstate-guard-check[3276639]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=52C(hi:95/lo:80)
Dec 01 10:25:44 evo-x2 thermal-pstate-guard-check[3385246]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 10:35:45 evo-x2 thermal-pstate-guard-check[3676539]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=52C(hi:95/lo:80)
Dec 01 10:36:05 evo-x2 thermal-pstate-guard-check[3684973]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 10:46:07 evo-x2 thermal-pstate-guard-check[3879718]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=53C(hi:95/lo:80)
Dec 01 10:46:27 evo-x2 thermal-pstate-guard-check[3888837]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 10:56:21 evo-x2 thermal-pstate-guard-check[4102046]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=53C(hi:95/lo:80)
Dec 01 10:56:41 evo-x2 thermal-pstate-guard-check[4122725]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 11:05:53 evo-x2 thermal-pstate-guard-check[162230]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=54C(hi:95/lo:80)
Dec 01 11:06:12 evo-x2 thermal-pstate-guard-check[167376]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 11:16:06 evo-x2 thermal-pstate-guard-check[416575]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=56C(hi:95/lo:80)
Dec 01 11:16:26 evo-x2 thermal-pstate-guard-check[427025]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 11:25:38 evo-x2 thermal-pstate-guard-check[609746]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=60C(hi:95/lo:80)
Dec 01 11:25:58 evo-x2 thermal-pstate-guard-check[617362]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 11:35:59 evo-x2 thermal-pstate-guard-check[806520]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=55C(hi:95/lo:80)
Dec 01 11:36:29 evo-x2 thermal-pstate-guard-check[822599]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 11:50:43 evo-x2 thermal-pstate-guard-check[1091230]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=64C(hi:95/lo:80)
Dec 01 11:51:04 evo-x2 thermal-pstate-guard-check[1099899]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 12:00:25 evo-x2 thermal-pstate-guard-check[1293720]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=60C(hi:95/lo:80)
Dec 01 12:00:45 evo-x2 thermal-pstate-guard-check[1302528]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 12:11:07 evo-x2 thermal-pstate-guard-check[1514128]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=65C(hi:95/lo:80)
Dec 01 12:11:27 evo-x2 thermal-pstate-guard-check[1521771]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 12:21:18 evo-x2 thermal-pstate-guard-check[1694139]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=52C(hi:95/lo:80)
Dec 01 12:21:37 evo-x2 thermal-pstate-guard-check[1707910]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 01 12:31:18 evo-x2 thermal-pstate-guard-check[1898781]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=60C(hi:95/lo:80)
Dec 01 12:31:38 evo-x2 thermal-pstate-guard-check[1914074]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 01 12:41:30 evo-x2 thermal-pstate-guard-check[2101947]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=54C(hi:95/lo:80)
Dec 01 12:45:40 evo-x2 thermal-pstate-guard-check[2182203]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 12:55:54 evo-x2 thermal-pstate-guard-check[2377679]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=52C(hi:95/lo:80)
Dec 01 12:56:13 evo-x2 thermal-pstate-guard-check[2385528]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 01 13:06:12 evo-x2 thermal-pstate-guard-check[2608439]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=60C(hi:95/lo:80)
Dec 01 13:06:32 evo-x2 thermal-pstate-guard-check[2624086]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 13:13:16 evo-x2 thermal-pstate-guard-check[2768459]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=47C(hi:95/lo:80)
Dec 01 13:15:50 evo-x2 thermal-pstate-guard-check[2818857]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 01 13:26:11 evo-x2 thermal-pstate-guard-check[3028990]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=53C(hi:95/lo:80)
Dec 01 13:26:30 evo-x2 thermal-pstate-guard-check[3042106]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 01 13:36:35 evo-x2 thermal-pstate-guard-check[3231408]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=61C(hi:95/lo:80)
Dec 01 13:40:44 evo-x2 thermal-pstate-guard-check[3299685]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 13:50:54 evo-x2 thermal-pstate-guard-check[3494841]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=53C(hi:95/lo:80)
Dec 01 13:51:13 evo-x2 thermal-pstate-guard-check[3498842]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 14:01:17 evo-x2 thermal-pstate-guard-check[3701551]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=52C(hi:95/lo:80)
Dec 01 14:01:36 evo-x2 thermal-pstate-guard-check[3716501]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 01 14:11:27 evo-x2 thermal-pstate-guard-check[3901549]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=54C(hi:95/lo:80)
Dec 01 14:11:46 evo-x2 thermal-pstate-guard-check[3918947]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 01 14:18:42 evo-x2 thermal-pstate-guard-check[23166]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=71C(hi:95/lo:80)
Dec 01 14:19:03 evo-x2 thermal-pstate-guard-check[38200]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 14:25:16 evo-x2 thermal-pstate-guard-check[230633]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=66C(hi:95/lo:80)
Dec 01 14:25:36 evo-x2 thermal-pstate-guard-check[242082]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 14:57:11 evo-x2 thermal-pstate-guard-check[1811743]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=79C(hi:95/lo:80)
Dec 01 14:57:31 evo-x2 thermal-pstate-guard-check[1844989]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 16:09:21 evo-x2 thermal-pstate-guard-check[1810219]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=66C(hi:95/lo:80)
Dec 01 16:09:41 evo-x2 thermal-pstate-guard-check[1824312]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 16:25:43 evo-x2 thermal-pstate-guard-check[2565064]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=79C(hi:95/lo:80)
Dec 01 16:26:03 evo-x2 thermal-pstate-guard-check[2585153]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 01 16:40:44 evo-x2 thermal-pstate-guard-check[3433578]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=80C(hi:95/lo:80)
Dec 01 16:41:03 evo-x2 thermal-pstate-guard-check[3447313]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 17:25:55 evo-x2 thermal-pstate-guard-check[1552399]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=76C(hi:95/lo:80)
Dec 01 17:26:16 evo-x2 thermal-pstate-guard-check[1574846]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 01 17:32:27 evo-x2 thermal-pstate-guard-check[1864771]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=65C(hi:95/lo:80)
Dec 01 17:32:50 evo-x2 thermal-pstate-guard-check[1880164]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 17:39:05 evo-x2 thermal-pstate-guard-check[2037798]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=43C(hi:95/lo:80)
Dec 01 19:01:18 evo-x2 thermal-pstate-guard-check[3602742]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 01 20:21:20 evo-x2 thermal-pstate-guard-check[2977584]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=64C(hi:95/lo:80)
Dec 01 20:21:39 evo-x2 thermal-pstate-guard-check[2991663]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 20:27:41 evo-x2 thermal-pstate-guard-check[3213010]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=59C(hi:95/lo:80)
Dec 01 20:28:00 evo-x2 thermal-pstate-guard-check[3216482]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 20:34:01 evo-x2 thermal-pstate-guard-check[3374404]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=59C(hi:95/lo:80)
Dec 01 20:34:21 evo-x2 thermal-pstate-guard-check[3386298]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 20:40:22 evo-x2 thermal-pstate-guard-check[3555320]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=70C(hi:95/lo:80)
Dec 01 20:40:42 evo-x2 thermal-pstate-guard-check[3562087]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 01 20:46:43 evo-x2 thermal-pstate-guard-check[3753539]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=67C(hi:95/lo:80)
Dec 01 20:47:03 evo-x2 thermal-pstate-guard-check[3758226]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 20:53:15 evo-x2 thermal-pstate-guard-check[3959523]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=59C(hi:95/lo:80)
Dec 01 20:53:35 evo-x2 thermal-pstate-guard-check[3969256]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 20:59:49 evo-x2 thermal-pstate-guard-check[4866]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=68C(hi:95/lo:80)
Dec 01 21:00:09 evo-x2 thermal-pstate-guard-check[15929]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 01 21:06:18 evo-x2 thermal-pstate-guard-check[190713]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=64C(hi:95/lo:80)
Dec 01 21:06:39 evo-x2 thermal-pstate-guard-check[205795]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 21:12:46 evo-x2 thermal-pstate-guard-check[458014]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=60C(hi:95/lo:80)
Dec 01 21:13:08 evo-x2 thermal-pstate-guard-check[465817]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 21:19:21 evo-x2 thermal-pstate-guard-check[716387]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=59C(hi:95/lo:80)
Dec 01 21:19:41 evo-x2 thermal-pstate-guard-check[743629]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 01 21:30:56 evo-x2 thermal-pstate-guard-check[1437681]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=64C(hi:95/lo:80)
Dec 01 21:31:16 evo-x2 thermal-pstate-guard-check[1476048]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 21:37:28 evo-x2 thermal-pstate-guard-check[1737863]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=60C(hi:95/lo:80)
Dec 01 21:37:50 evo-x2 thermal-pstate-guard-check[1753464]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 21:43:59 evo-x2 thermal-pstate-guard-check[1908841]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=57C(hi:95/lo:80)
Dec 01 21:44:19 evo-x2 thermal-pstate-guard-check[1915815]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 21:50:20 evo-x2 thermal-pstate-guard-check[2108398]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=62C(hi:95/lo:80)
Dec 01 21:50:40 evo-x2 thermal-pstate-guard-check[2122179]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 21:56:40 evo-x2 thermal-pstate-guard-check[2262238]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=54C(hi:95/lo:80)
Dec 01 21:57:00 evo-x2 thermal-pstate-guard-check[2269776]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 22:04:03 evo-x2 thermal-pstate-guard-check[2412580]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=49C(hi:95/lo:80)
Dec 01 22:05:58 evo-x2 thermal-pstate-guard-check[2446465]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 22:12:10 evo-x2 thermal-pstate-guard-check[2560285]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=51C(hi:95/lo:80)
Dec 01 22:12:31 evo-x2 thermal-pstate-guard-check[2575665]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 22:18:49 evo-x2 thermal-pstate-guard-check[2681248]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=49C(hi:95/lo:80)
Dec 01 22:19:09 evo-x2 thermal-pstate-guard-check[2686242]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 22:25:24 evo-x2 thermal-pstate-guard-check[2789279]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=46C(hi:95/lo:80)
Dec 01 22:25:54 evo-x2 thermal-pstate-guard-check[2796793]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 01 22:36:17 evo-x2 thermal-pstate-guard-check[2971775]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=54C(hi:95/lo:80)
Dec 01 22:36:37 evo-x2 thermal-pstate-guard-check[2981322]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 22:42:54 evo-x2 thermal-pstate-guard-check[3083689]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=54C(hi:95/lo:80)
Dec 01 22:43:15 evo-x2 thermal-pstate-guard-check[3088455]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 01 22:49:32 evo-x2 thermal-pstate-guard-check[3192105]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=45C(hi:95/lo:80)
Dec 01 22:50:53 evo-x2 thermal-pstate-guard-check[3213058]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 23:00:56 evo-x2 thermal-pstate-guard-check[3385052]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=51C(hi:95/lo:80)
Dec 01 23:01:15 evo-x2 thermal-pstate-guard-check[3391862]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 01 23:11:40 evo-x2 thermal-pstate-guard-check[3559773]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=49C(hi:95/lo:80)
Dec 01 23:16:01 evo-x2 thermal-pstate-guard-check[3631428]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 01 23:31:46 evo-x2 thermal-pstate-guard-check[3888755]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=50C(hi:95/lo:80)
Dec 01 23:36:16 evo-x2 thermal-pstate-guard-check[3962561]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 01 23:56:25 evo-x2 thermal-pstate-guard-check[84497]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=44C(hi:95/lo:80)
Dec 02 00:00:13 evo-x2 thermal-pstate-guard-check[149721]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 02 00:11:11 evo-x2 thermal-pstate-guard-check[351919]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=51C(hi:95/lo:80)
Dec 02 00:16:03 evo-x2 thermal-pstate-guard-check[435309]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 02 00:29:08 evo-x2 thermal-pstate-guard-check[669649]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=45C(hi:95/lo:80)
Dec 02 00:31:30 evo-x2 thermal-pstate-guard-check[812638]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 02 00:56:24 evo-x2 thermal-pstate-guard-check[1258264]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=50C(hi:95/lo:80)
Dec 02 00:56:44 evo-x2 thermal-pstate-guard-check[1267854]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 02 01:16:16 evo-x2 thermal-pstate-guard-check[1580718]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=50C(hi:95/lo:80)
Dec 02 01:16:36 evo-x2 thermal-pstate-guard-check[1590413]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 02 02:46:13 evo-x2 thermal-pstate-guard-check[3053839]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=53C(hi:95/lo:80)
Dec 02 02:46:32 evo-x2 thermal-pstate-guard-check[3057588]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 02 03:01:03 evo-x2 thermal-pstate-guard-check[3303872]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=51C(hi:95/lo:80)
Dec 02 03:01:22 evo-x2 thermal-pstate-guard-check[3311174]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 02 03:16:16 evo-x2 thermal-pstate-guard-check[3558707]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=51C(hi:95/lo:80)
Dec 02 03:16:36 evo-x2 thermal-pstate-guard-check[3566058]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 02 03:56:18 evo-x2 thermal-pstate-guard-check[24260]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=45C(hi:95/lo:80)
Dec 02 04:01:46 evo-x2 thermal-pstate-guard-check[168541]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 02 04:11:53 evo-x2 thermal-pstate-guard-check[447357]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=51C(hi:95/lo:80)
Dec 02 04:12:13 evo-x2 thermal-pstate-guard-check[458467]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 02 04:22:23 evo-x2 thermal-pstate-guard-check[832878]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=59C(hi:95/lo:80)
Dec 02 04:22:43 evo-x2 thermal-pstate-guard-check[851982]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 05:23:29 evo-x2 thermal-pstate-guard-check[4116172]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=76C(hi:95/lo:80)
Dec 02 05:23:50 evo-x2 thermal-pstate-guard-check[4139915]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 02 05:29:54 evo-x2 thermal-pstate-guard-check[255492]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=75C(hi:95/lo:80)
Dec 02 05:30:14 evo-x2 thermal-pstate-guard-check[270047]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 02 07:11:15 evo-x2 thermal-pstate-guard-check[1317940]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=78C(hi:95/lo:80)
Dec 02 07:11:34 evo-x2 thermal-pstate-guard-check[1346606]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 02 07:20:20 evo-x2 thermal-pstate-guard-check[1835715]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=75C(hi:95/lo:80)
Dec 02 07:20:40 evo-x2 thermal-pstate-guard-check[1850385]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 02 07:32:56 evo-x2 thermal-pstate-guard-check[2623716]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=72C(hi:95/lo:80)
Dec 02 07:33:16 evo-x2 thermal-pstate-guard-check[2642468]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 02 07:42:35 evo-x2 thermal-pstate-guard-check[3090418]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=77C(hi:95/lo:80)
Dec 02 07:42:53 evo-x2 thermal-pstate-guard-check[3107782]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 07:49:10 evo-x2 thermal-pstate-guard-check[3499017]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=79C(hi:95/lo:80)
Dec 02 07:49:29 evo-x2 thermal-pstate-guard-check[3521936]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 02 07:55:36 evo-x2 thermal-pstate-guard-check[3902908]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=63C(hi:95/lo:80)
Dec 02 07:55:55 evo-x2 thermal-pstate-guard-check[3908945]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 08:02:00 evo-x2 thermal-pstate-guard-check[4172893]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=49C(hi:95/lo:80)
Dec 02 08:03:40 evo-x2 thermal-pstate-guard-check[16182]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 02 08:09:54 evo-x2 thermal-pstate-guard-check[178743]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=53C(hi:95/lo:80)
Dec 02 08:10:14 evo-x2 thermal-pstate-guard-check[189051]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 02 08:24:29 evo-x2 thermal-pstate-guard-check[578904]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=57C(hi:95/lo:80)
Dec 02 08:28:53 evo-x2 thermal-pstate-guard-check[679863]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 02 08:39:45 evo-x2 thermal-pstate-guard-check[946503]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=62C(hi:95/lo:80)
Dec 02 08:43:48 evo-x2 thermal-pstate-guard-check[1091191]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 02 08:50:01 evo-x2 thermal-pstate-guard-check[1252109]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=59C(hi:95/lo:80)
Dec 02 08:50:22 evo-x2 thermal-pstate-guard-check[1260555]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 02 08:59:11 evo-x2 thermal-pstate-guard-check[1520902]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=62C(hi:95/lo:80)
Dec 02 08:59:31 evo-x2 thermal-pstate-guard-check[1537423]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 09:06:43 evo-x2 thermal-pstate-guard-check[1718817]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=56C(hi:95/lo:80)
Dec 02 09:07:07 evo-x2 thermal-pstate-guard-check[1727902]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=95C(hi:95/lo:80)
Dec 02 09:14:21 evo-x2 thermal-pstate-guard-check[1919584]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=60C(hi:95/lo:80)
Dec 02 09:14:41 evo-x2 thermal-pstate-guard-check[1927465]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 09:24:32 evo-x2 thermal-pstate-guard-check[2203812]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=58C(hi:95/lo:80)
Dec 02 09:24:52 evo-x2 thermal-pstate-guard-check[2207505]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 09:39:06 evo-x2 thermal-pstate-guard-check[2525055]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=56C(hi:95/lo:80)
Dec 02 09:39:26 evo-x2 thermal-pstate-guard-check[2538496]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 02 10:03:51 evo-x2 thermal-pstate-guard-check[3136032]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=62C(hi:95/lo:80)
Dec 02 10:04:11 evo-x2 thermal-pstate-guard-check[3157682]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 10:10:42 evo-x2 thermal-pstate-guard-check[3364079]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=63C(hi:95/lo:80)
Dec 02 10:11:03 evo-x2 thermal-pstate-guard-check[3387634]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 02 10:24:18 evo-x2 thermal-pstate-guard-check[4097371]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=74C(hi:95/lo:80)
Dec 02 10:24:38 evo-x2 thermal-pstate-guard-check[4107409]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 11:08:01 evo-x2 thermal-pstate-guard-check[1932640]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=69C(hi:95/lo:80)
Dec 02 11:08:21 evo-x2 thermal-pstate-guard-check[1970021]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 11:29:25 evo-x2 thermal-pstate-guard-check[3119364]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=71C(hi:95/lo:80)
Dec 02 11:29:44 evo-x2 thermal-pstate-guard-check[3132987]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 11:35:51 evo-x2 thermal-pstate-guard-check[3369081]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=80C(hi:95/lo:80)
Dec 02 11:36:11 evo-x2 thermal-pstate-guard-check[3390137]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 11:44:04 evo-x2 thermal-pstate-guard-check[3677231]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=58C(hi:95/lo:80)
Dec 02 11:44:23 evo-x2 thermal-pstate-guard-check[3691109]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 11:54:54 evo-x2 thermal-pstate-guard-check[3898761]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=58C(hi:95/lo:80)
Dec 02 11:58:09 evo-x2 thermal-pstate-guard-check[3964969]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 02 12:09:27 evo-x2 thermal-pstate-guard-check[21266]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=60C(hi:95/lo:80)
Dec 02 12:09:47 evo-x2 thermal-pstate-guard-check[32448]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 02 12:19:19 evo-x2 thermal-pstate-guard-check[239024]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=67C(hi:95/lo:80)
Dec 02 12:19:39 evo-x2 thermal-pstate-guard-check[255114]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 12:30:11 evo-x2 thermal-pstate-guard-check[651537]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=76C(hi:95/lo:80)
Dec 02 12:30:31 evo-x2 thermal-pstate-guard-check[659884]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=99C(hi:95/lo:80)
Dec 02 12:36:41 evo-x2 thermal-pstate-guard-check[854783]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=62C(hi:95/lo:80)
Dec 02 12:37:02 evo-x2 thermal-pstate-guard-check[862245]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 12:43:22 evo-x2 thermal-pstate-guard-check[990897]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=59C(hi:95/lo:80)
Dec 02 12:43:42 evo-x2 thermal-pstate-guard-check[1002385]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 12:49:54 evo-x2 thermal-pstate-guard-check[1145467]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=68C(hi:95/lo:80)
Dec 02 12:50:13 evo-x2 thermal-pstate-guard-check[1153733]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 02 12:56:29 evo-x2 thermal-pstate-guard-check[1326829]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=64C(hi:95/lo:80)
Dec 02 12:56:50 evo-x2 thermal-pstate-guard-check[1334175]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 13:03:08 evo-x2 thermal-pstate-guard-check[1523708]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=79C(hi:95/lo:80)
Dec 02 13:03:29 evo-x2 thermal-pstate-guard-check[1546952]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 13:09:56 evo-x2 thermal-pstate-guard-check[1703312]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=64C(hi:95/lo:80)
Dec 02 13:12:33 evo-x2 thermal-pstate-guard-check[1753869]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 02 13:19:15 evo-x2 thermal-pstate-guard-check[1907649]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=61C(hi:95/lo:80)
Dec 02 13:19:35 evo-x2 thermal-pstate-guard-check[1921112]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 02 13:26:22 evo-x2 thermal-pstate-guard-check[2080640]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=62C(hi:95/lo:80)
Dec 02 13:26:42 evo-x2 thermal-pstate-guard-check[2084170]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 02 13:32:56 evo-x2 thermal-pstate-guard-check[2250087]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=65C(hi:95/lo:80)
Dec 02 13:33:16 evo-x2 thermal-pstate-guard-check[2254726]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=97C(hi:95/lo:80)
Dec 02 13:39:22 evo-x2 thermal-pstate-guard-check[2435822]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=66C(hi:95/lo:80)
Dec 02 13:39:42 evo-x2 thermal-pstate-guard-check[2449197]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 13:45:50 evo-x2 thermal-pstate-guard-check[2599043]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=59C(hi:95/lo:80)
Dec 02 13:46:20 evo-x2 thermal-pstate-guard-check[2610638]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
Dec 02 13:52:43 evo-x2 thermal-pstate-guard-check[2811433]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=61C(hi:95/lo:80)
Dec 02 13:53:41 evo-x2 thermal-pstate-guard-check[2837298]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=98C(hi:95/lo:80)
Dec 02 14:00:05 evo-x2 thermal-pstate-guard-check[2990050]: thermal-pstate-guard: THERMAL THROTTLE EXIT: amd_pstate restored to active + performance after 30x cool ticks: k10temp=67C(hi:95/lo:80)
Dec 02 14:01:16 evo-x2 thermal-pstate-guard-check[3043093]: thermal-pstate-guard: THERMAL THROTTLE ENTER: amd_pstate -> guided after 2x hot ticks: k10temp=96C(hi:95/lo:80)
```

## Kernel panic/BUG/oops lines

```
```

## pstore (EFI) crash dump and kdump capture line (read from the next boot)

systemd-pstore.service archives the EFI pstore dump of a panic at the start of the boot AFTER the crash, so this section reads the NEXT boot, not this one. With a crash image loaded the surviving dump is often the log of the CAPTURE kernel (512 MiB kernel: "N pages RAM" below 2000000), not of the main kernel: the token says whose log it is (decoded by scripts/lib/pstore-records.sh).
Records: journalctl -b <next boot> -o json SYSLOG_IDENTIFIER=systemd-pstore, the validated unprivileged selector (on systemd 262 _SYSTEMD_UNIT=systemd-pstore.service and _COMM=systemd-pstore match nothing; /var/lib/systemd/pstore and /var/crash are root-only).
kdump: the journal of the 10 min after the cut, matched on the two lines kdump-save.service prints ("kdump-save: wrote /var/crash/" = saved, "kdump-save: vmcore-dmesg FAILED" = failed; modules/nixos/services/_kdump-capture-units.nix).
An empty read is never evidence: records=0 means "that boot archived no dump", never "no crash".
Next boot: 9fa2b09d718f4d389aba4884bdcff140
kdump capture boot (the pulled boot itself carries elfcorehdr= on its kernel command line): no
token=main-kernel-panic-captured
kernel=main
basis=uptime
records=17
lines=347
pages_ram=
max_uptime_s=124482
min_kb=
deadlocked=0
panic_lines=1
kinds=Panic#1
epochs=1796218135
bytes=27831
part_range=17..1
gaps=
journal_entries=17
archive_hits=0
fetch=ok

Records (17; dump order, highest part first: Part1 holds the newest lines):

```
- record=Panic#1 Part17 archive=1796218135/001/dmesg-efi_pstore-179621813517001 bytes=1672 first-line: <30>[    6.093147] systemd[1]: Platform Persistent Storage Archival skipped, unmet condition check ConditionDirectoryNotEmpty=/sys/fs/pstore
- record=Panic#1 Part16 archive=1796218135/001/dmesg-efi_pstore-179621813516001 bytes=1689 first-line: <30>[    6.137748] systemd[1]: Finished Load/Save OS Random Seed.
- record=Panic#1 Part15 archive=1796218135/001/dmesg-efi_pstore-179621813515001 bytes=1621 first-line: <6>[    6.173418] r8169 0000:c1:00.0 eno1: renamed from eth0
- record=Panic#1 Part14 archive=1796218135/001/dmesg-efi_pstore-179621813514001 bytes=1581 first-line: <6>[    6.195068] input: HD-Audio Generic HDMI/DP,pcm=3 as /devices/pci0000:00/0000:00:08.1/0000:c6:00.1/sound/card1/input21
- record=Panic#1 Part13 archive=1796218135/001/dmesg-efi_pstore-179621813513001 bytes=1610 first-line: <6>[    6.220600] input: HD-Audio Generic Front Line Out as /devices/pci0000:00/0000:00:08.1/0000:c6:00.6/sound/card2/input27
- record=Panic#1 Part12 archive=1796218135/001/dmesg-efi_pstore-179621813512001 bytes=1654 first-line: <30>[    6.353513] systemd[1]: Starting Apply Kernel Variables...
- record=Panic#1 Part11 archive=1796218135/001/dmesg-efi_pstore-179621813511001 bytes=1579 first-line: <6>[    6.887619] BTRFS info (device nvme0n1p8): using crc32c checksum algorithm
- record=Panic#1 Part10 archive=1796218135/001/dmesg-efi_pstore-179621813510001 bytes=1652 first-line: <30>[    6.924576] systemd[1]: Mounted /home/hermes.
- record=Panic#1 Part9 archive=1796218135/001/dmesg-efi_pstore-179621813509001 bytes=1646 first-line: <5>[    6.956394] sd 0:0:0:0: Attached scsi generic sg0 type 0
- record=Panic#1 Part8 archive=1796218135/001/dmesg-efi_pstore-179621813508001 bytes=1614 first-line: <4>[    6.964689] sd 0:0:0:0: [sda] Assuming drive cache: write through
- record=Panic#1 Part7 archive=1796218135/001/dmesg-efi_pstore-179621813507001 bytes=1612 first-line: <6>[    7.883981] BTRFS: device label rust-cache devid 1 transid 48806 /dev/sdc1 (8:33) scanned by mount (1222)
- record=Panic#1 Part6 archive=1796218135/001/dmesg-efi_pstore-179621813506001 bytes=1642 first-line: <6>[   11.608483] r8169 0000:c1:00.0 eno1: Link is Up - 2.5Gbps/Full - flow control off
- record=Panic#1 Part5 archive=1796218135/001/dmesg-efi_pstore-179621813505001 bytes=1685 first-line: <6>[ 3507.424880] hid-generic 0003:3151:402D.0009: input,hidraw0: USB HID v1.11 Mouse [       2.4G Wireless Mouse] on usb-0000:c6:00.4-1/input0
- record=Panic#1 Part4 archive=1796218135/001/dmesg-efi_pstore-179621813504001 bytes=1611 first-line: <46>[19400.694760] systemd-journald[1053]: Under memory pressure, flushing caches.
- record=Panic#1 Part3 archive=1796218135/001/dmesg-efi_pstore-179621813503001 bytes=1674 first-line: <46>[45934.163984] systemd-journald[1053]: Under memory pressure, flushing caches.
- record=Panic#1 Part2 archive=1796218135/001/dmesg-efi_pstore-179621813502001 bytes=1632 first-line: <46>[94408.186874] systemd-journald[1053]: Under memory pressure, flushing caches.
- record=Panic#1 Part1 archive=1796218135/001/dmesg-efi_pstore-179621813501001 bytes=1657 first-line: <6>[124482.771011]  schedule+0x28/0xa0
```

kdump: capture UNKNOWN: the pstore dump is the panic text of the main kernel, but no kdump-save journal line exists in the 10 min after the cut (the capture boot may not have persisted its journal; read /var/crash as root before concluding the vmcore-dmesg is missing).
kdump dump census: none (no dump directory and no deadman note of the capture window in /var/crash).

## Remote log tail — ClickHouse death window (signoz_logs.distributed_logs_v2)

Death window per M22: [journal cut -> next boot], epoch-ns UTC. At a watchdog death the local journal loses its final ~30-90s to flush lag; when the OTel->ClickHouse pipeline is alive the remote tail is FRESHER than the journal cut (#36: newest row 5s before the cut), and when the collector died pre-death the pipeline is silently DARK (#37: 4h19m outage).
Window: 1796218133000000000 -> 1796218135000000000 epoch-ns UTC (2026-12-02 13:28:53 -> 2026-12-02 13:28:55 UTC)
Control window (positive control, 2026-11-26): 1796217533000000000 -> 1796218133000000000 epoch-ns UTC (2026-12-02 13:18:53 -> 2026-12-02 13:28:53 UTC), the 600 s before the cut; the verdict below rests on BOTH windows, so 0 rows after the cut alone are never read as a dead pipeline.
Verdict: alive-behind. The pipeline was alive BEFORE the journal cut: the control window (the 600 s before the cut) holds 16698 row(s), newest 1796218127129802000 = 2026-12-02 13:28:47 UTC, 5 s before the cut. The death window holds 0 rows because the remote tail is BEHIND the journal cut, so the empty window is NOT evidence of a dead pipeline (until 2026-11-26 this state was reported as a dark pipeline). ClickHouse holds nothing newer than the cut: the final flush gap of the journal is NOT covered by the remote tail for this boot.

```
```
