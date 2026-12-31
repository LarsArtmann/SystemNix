# Boot evidence pull: id8 9fa2b09d (full: 9fa2b09d718f4d389aba4884bdcff140)

Pulled 2026-12-03 19:37 UTC by scripts/boot-evidence-pull.sh (canonical sections; parameterizes the freeze-27/28 bespoke pulls).
Boot window: 2026-12-02 14:28:55 -> 2026-12-02 14:39:07 (journalctl --list-boots).
Pre-vacuum gate: this file is the docs/status evidence for boot id8 9fa2b09d — commit it, then re-run scripts/pre-vacuum-evidence-gate.sh.

## Boot boundary (first 3 / last 12 lines — crash-vs-clean-shutdown discriminator)

### First 3 lines

```
Dec 02 14:28:55 evo-x2 kernel: Linux version 7.3.6 (nixbld@localhost) (gcc (GCC) 16.2.0, GNU ld (GNU Binutils) 2.46) #1-NixOS SMP PREEMPT_DYNAMIC @1795419864
Dec 02 14:28:55 evo-x2 kernel: Command line: elfcorehdr=0x36000000 init=/nix/store/q0g8bhvcj9jfzx8di472p66kbxgajwym-nixos-system-evo-x2-26.11.20261124.58d0d3e/init irqpoll maxcpus=1 reset_devices 1 boot.shell_on_fail
Dec 02 14:28:55 evo-x2 kernel: x86/split lock detection: #DB: warning on user-space bus_locks
```

### Last 12 lines

```
Dec 02 14:29:18 evo-x2 systemd[1]: Mounted Arbitrary Executable File Formats File System.
Dec 02 14:29:18 evo-x2 systemd[1]: Finished Set Up Additional Binary Formats.
Dec 02 14:29:18 evo-x2 kernel: BTRFS info (device sda): enabling free space tree
Dec 02 14:29:18 evo-x2 kernel: BTRFS info (device sda): use zstd compression, level 3
Dec 02 14:29:18 evo-x2 systemd[1]: Mounted /mnt/pool.
Dec 02 14:29:18 evo-x2 systemd[1]: Startup finished in 32.018s (firmware) + 1.419s (loader) + 822ms (kernel) + 5.950s (initrd) + 16.582s (userspace) = 56.793s.
Dec 02 14:39:07 evo-x2 systemd[1]: home-lars-.cache-nix.automount: Deactivated successfully.
Dec 02 14:39:07 evo-x2 systemd[1]: Unset automount home-lars-.cache-nix.automount.
Dec 02 14:39:07 evo-x2 systemd[1]: Unmounting /home/lars/.cache...
Dec 02 14:39:07 evo-x2 systemd[1]: home-lars-.cache.mount: Deactivated successfully.
Dec 02 14:39:07 evo-x2 systemd[1]: Unmounted /home/lars/.cache.
Dec 02 14:39:07 evo-x2 systemd[1]: home-lars-.cache.mount: Consumed 8ms CPU time over 10min 728ms wall clock time, 5.1M memory peak, 2.1M read from disk.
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
Next boot: 9d597963cd194dbaaf68b2e1d2391879
kdump capture boot (the pulled boot itself carries elfcorehdr= on its kernel command line): yes (elfcorehdr= on its kernel command line)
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
Window: 1796218747000000000 -> 1796218903000000000 epoch-ns UTC (2026-12-02 13:39:07 -> 2026-12-02 13:41:43 UTC)
Control window (positive control, 2026-11-26): 1796218147000000000 -> 1796218747000000000 epoch-ns UTC (2026-12-02 13:29:07 -> 2026-12-02 13:39:07 UTC), the 600 s before the cut; the verdict below rests on BOTH windows, so 0 rows after the cut alone are never read as a dead pipeline.
Verdict: dark. 0 rows in the control window (the 600 s before the cut) and 0 rows in the death window: the pipeline emitted nothing across the cut.
Per M22: ClickHouse absence is NOT evidence of absence: the collector has a fatal-at-startup failure mode that silences the whole log pipeline (proven #37). Cross-check signoz-collector liveness across this boot BEFORE trusting the gap.

```
```
