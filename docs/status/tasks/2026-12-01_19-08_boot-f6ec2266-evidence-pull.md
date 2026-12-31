# Boot evidence pull: id8 f6ec2266 (full: f6ec2266df694eb9925cde3d114975b0)

Pulled 2026-12-01 19:08 UTC by scripts/boot-evidence-pull.sh (canonical sections; parameterizes the freeze-27/28 bespoke pulls).
Boot window: 2026-11-30 14:21:53 -> 2026-11-30 14:22:11 (journalctl --list-boots).
Pre-vacuum gate: this file is the docs/status evidence for boot id8 f6ec2266 — commit it, then re-run scripts/pre-vacuum-evidence-gate.sh.

## Boot boundary (first 3 / last 12 lines — crash-vs-clean-shutdown discriminator)

### First 3 lines

```
Nov 30 14:21:53 evo-x2 kernel: Linux version 7.3.6 (nixbld@localhost) (gcc (GCC) 16.2.0, GNU ld (GNU Binutils) 2.46) #1-NixOS SMP PREEMPT_DYNAMIC @1795419864
Nov 30 14:21:53 evo-x2 kernel: Command line: initrd=\EFI\nixos\qf7inwllv5hwcph3gf3kbfx34qza0bmg-initrd-linux-7.3.6-initrd.efi init=/nix/store/gagbaqkxid5gz81dbz4sabsq6752q1r6-nixos-system-evo-x2-26.11.20261124.58d0d3e/init iommu.passthrough=0 crash_kexec_post_notifiers tpm.disabled=1 amdgpu.lockup_timeout=30000 amdgpu.gpu_recovery=1 amd_pstate=active amdgpu.ttm.pages_limit=31457280 amd_iommu=on module_blacklist=serial8250 nvme_core.default_ps_max_latency_us=0 console=tty2 console=tty1 delayacct root=fstab loglevel=7 lsm=landlock,yama,bpf crashkernel=512M nmi_watchdog=panic softlockup_panic=1
Nov 30 14:21:53 evo-x2 kernel: x86/split lock detection: #DB: warning on user-space bus_locks
```

### Last 12 lines

```
Nov 30 14:22:10 evo-x2 systemd[1]: Platform Persistent Storage Archival skipped, unmet condition check ConditionDirectoryNotEmpty=/sys/fs/pstore
Nov 30 14:22:10 evo-x2 systemd[1]: Early TPM SRK Setup skipped, unmet condition check ConditionSecurity=measured-os
Nov 30 14:22:10 evo-x2 systemd[1]: TPM SRK Setup skipped, unmet condition check ConditionSecurity=measured-os
Nov 30 14:22:10 evo-x2 systemd[1]: Update is Completed skipped, no trigger condition checks were met.
Nov 30 14:22:10 evo-x2 kernel: BTRFS info (device sda): first mount of filesystem f981fc51-e1c2-419d-8c5f-e7b2a6f6c00f
Nov 30 14:22:10 evo-x2 kernel: BTRFS info (device sda): using crc32c checksum algorithm
Nov 30 14:22:10 evo-x2 systemd[1]: suid-sgid-wrappers.service: Deactivated successfully.
Nov 30 14:22:10 evo-x2 systemd[1]: Finished Create SUID/SGID Wrappers.
Nov 30 14:22:11 evo-x2 kernel: BTRFS info (device sda): enabling free space tree
Nov 30 14:22:11 evo-x2 kernel: BTRFS info (device sda): use zstd compression, level 3
Nov 30 14:22:11 evo-x2 systemd[1]: Mounted /mnt/pool.
Nov 30 14:22:11 evo-x2 systemd[1]: Startup finished in 6.896s (firmware) + 1.452s (loader) + 1.894s (kernel) + 3.874s (initrd) + 13.408s (userspace) = 27.524s.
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
Next boot: 3bcd8c1636434190a675f3837b2e371f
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
Window: 1796044931000000000 -> 1796045223000000000 epoch-ns UTC (2026-11-30 13:22:11 -> 2026-11-30 13:27:03 UTC)
Control window (positive control, 2026-11-26): 1796044331000000000 -> 1796044931000000000 epoch-ns UTC (2026-11-30 13:12:11 -> 2026-11-30 13:22:11 UTC), the 600 s before the cut; the verdict below rests on BOTH windows, so 0 rows after the cut alone are never read as a dead pipeline.
Verdict: dark. 0 rows in the control window (the 600 s before the cut) and 0 rows in the death window: the pipeline emitted nothing across the cut.
Per M22: ClickHouse absence is NOT evidence of absence: the collector has a fatal-at-startup failure mode that silences the whole log pipeline (proven #37). Cross-check signoz-collector liveness across this boot BEFORE trusting the gap.

```
```
