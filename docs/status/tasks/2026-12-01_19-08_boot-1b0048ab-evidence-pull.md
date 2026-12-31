# Boot evidence pull: id8 1b0048ab (full: 1b0048ab5f3741098745664a04deb7d7)

Pulled 2026-12-01 19:08 UTC by scripts/boot-evidence-pull.sh (canonical sections; parameterizes the freeze-27/28 bespoke pulls).
Boot window: 2026-12-01 03:07:04 -> 2026-12-01 03:08:39 (journalctl --list-boots).
Pre-vacuum gate: this file is the docs/status evidence for boot id8 1b0048ab — commit it, then re-run scripts/pre-vacuum-evidence-gate.sh.

## Boot boundary (first 3 / last 12 lines — crash-vs-clean-shutdown discriminator)

### First 3 lines

```
Dec 01 03:07:04 evo-x2 kernel: Linux version 7.3.6 (nixbld@localhost) (gcc (GCC) 16.2.0, GNU ld (GNU Binutils) 2.46) #1-NixOS SMP PREEMPT_DYNAMIC @1795419864
Dec 01 03:07:04 evo-x2 kernel: Command line: initrd=\EFI\nixos\qf7inwllv5hwcph3gf3kbfx34qza0bmg-initrd-linux-7.3.6-initrd.efi init=/nix/store/q0g8bhvcj9jfzx8di472p66kbxgajwym-nixos-system-evo-x2-26.11.20261124.58d0d3e/init iommu.passthrough=0 crash_kexec_post_notifiers tpm.disabled=1 amdgpu.lockup_timeout=30000 amdgpu.gpu_recovery=1 amd_pstate=active amdgpu.ttm.pages_limit=31457280 amd_iommu=on module_blacklist=serial8250 nvme_core.default_ps_max_latency_us=0 console=tty2 console=tty1 delayacct root=fstab loglevel=7 lsm=landlock,yama,bpf crashkernel=512M nmi_watchdog=panic softlockup_panic=1
Dec 01 03:07:04 evo-x2 kernel: x86/split lock detection: #DB: warning on user-space bus_locks
```

### Last 12 lines

```
Dec 01 03:07:11 evo-x2 systemd[1]: dev-disk-by\x2did-ata\x2dSanDisk_SDSSDA240G_174444471311\x2dpart1.device: Job dev-disk-by\x2did-ata\x2dSanDisk_SDSSDA240G_174444471311\x2dpart1.device/start failed with result 'timeout'.
Dec 01 03:07:11 evo-x2 systemd[1]: Finished Set Up Additional Binary Formats.
Dec 01 03:07:11 evo-x2 kernel: Bluetooth: hci0: Device setup in 1678799 usecs
Dec 01 03:07:11 evo-x2 kernel: Bluetooth: hci0: HCI Enhanced Setup Synchronous Connection command is advertised, but not supported.
Dec 01 03:07:15 evo-x2 (plymouth)[1083]: emergency.service: emergency.service: Unable to locate executable 'plymouth': No such file or directory
Dec 01 03:07:15 evo-x2 systemd[1]: systemd-rfkill.service: Deactivated successfully.
Dec 01 03:08:39 evo-x2 systemd[1]: dev-disk-by\x2dlabel-pool.device: Job dev-disk-by\x2dlabel-pool.device/start timed out.
Dec 01 03:08:39 evo-x2 systemd[1]: Timed out waiting for device /dev/disk/by-label/pool.
Dec 01 03:08:39 evo-x2 systemd[1]: Dependency failed for /mnt/pool.
Dec 01 03:08:39 evo-x2 systemd[1]: mnt-pool.mount: Job mnt-pool.mount/start failed with result 'dependency'.
Dec 01 03:08:39 evo-x2 systemd[1]: Startup finished in 6.502s (firmware) + 1.427s (loader) + 1.896s (kernel) + 3.478s (initrd) + 1min 30.404s (userspace) = 1min 43.708s.
Dec 01 03:08:39 evo-x2 systemd[1]: dev-disk-by\x2dlabel-pool.device: Job dev-disk-by\x2dlabel-pool.device/start failed with result 'timeout'.
```

## Census

- oom-lines: 0
- oom kill-pass join: 0 killed process(es) — 0 memcg-attested, 0 unit-joined, 0 unresolved
- guard-lines (memory-emergency-guard): 0
- thermal-THROTTLE-lines: 0
- kernel panic/BUG/oops lines: 0 (real kernel crash signatures only: Oops:, Kernel panic, kernel BUG, BUG:, general protection fault, unable to handle kernel paging request; command-line echoes and [drm] lines are not counted)

## Kernel OOM lines (all)

```
```

## OOM kill-pass join — memcg per killed process (kernel-attested or systemd unit-join, never inferred)

```
```

## memory-emergency-guard lines (all)

```
```

## THERMAL THROTTLE lines

```
```

## Kernel panic/BUG/oops lines

```
```

## pstore (EFI) crash dump and kdump capture line (read from the next boot)

systemd-pstore.service archives the EFI pstore dump of a panic at the start of the boot AFTER the crash, so this section reads the NEXT boot, not this one. With a crash image loaded the surviving dump is often the log of the CAPTURE kernel (512 MiB kernel: "N pages RAM" below 2000000), not of the main kernel: the token says whose log it is (decoded by scripts/lib/pstore-records.sh).
Records: journalctl -b <next boot> -o json SYSLOG_IDENTIFIER=systemd-pstore, the validated unprivileged selector (on systemd 262 _SYSTEMD_UNIT=systemd-pstore.service and _COMM=systemd-pstore match nothing; /var/lib/systemd/pstore and /var/crash are root-only).
kdump: the journal of the 10 min after the cut, matched on the two lines kdump-save.service prints ("kdump-save: wrote /var/crash/" = saved, "kdump-save: vmcore-dmesg FAILED" = failed; modules/nixos/services/_kdump-capture-units.nix).
An empty read is never evidence: records=0 means "that boot archived no dump", never "no crash".
Next boot: b1b1a8a38a92408caaf4b4e8b6221aa4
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
Window: 1796090919000000000 -> 1796091702000000000 epoch-ns UTC (2026-12-01 02:08:39 -> 2026-12-01 02:21:42 UTC)
Control window (positive control, 2026-11-26): 1796090319000000000 -> 1796090919000000000 epoch-ns UTC (2026-12-01 01:58:39 -> 2026-12-01 02:08:39 UTC), the 600 s before the cut; the verdict below rests on BOTH windows, so 0 rows after the cut alone are never read as a dead pipeline.
Verdict: dark. 0 rows in the control window (the 600 s before the cut) and 0 rows in the death window: the pipeline emitted nothing across the cut.
Per M22: ClickHouse absence is NOT evidence of absence: the collector has a fatal-at-startup failure mode that silences the whole log pipeline (proven #37). Cross-check signoz-collector liveness across this boot BEFORE trusting the gap.

```
```
