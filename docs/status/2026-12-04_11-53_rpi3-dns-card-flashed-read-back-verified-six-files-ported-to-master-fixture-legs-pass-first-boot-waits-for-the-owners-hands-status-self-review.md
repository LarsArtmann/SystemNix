# rpi3-dns bring-up, session 3: the card is flashed and verified, the six files are on master, the render fixture's rpi3 legs pass; the first boot waits for the owner's hands

**Scope line.** Report time `date`: 2026-12-04 11:53:34 CET. Shared tree `git rev-parse --short HEAD` at report time: `1b931a7cb`. Owner's instruction this session: the same execute-and-verify order as session 2, then "The SD card is yours!" (the go for the write; question g1 of the 05-18 report), then this report request. **Verified here** (command and result are in the sections): the flake-check gate of the worktree (rc 0), the completed whole-card backup cross-checked against the live card, the image's boot chain read back from the image, the flash script's dry-run with the real image (by hand and through the app), the write itself (script read-back from the media, plus four independent probes against the image two hours later), the port (byte equality of six files, same image derivation on the shared tree), and the render fixture built for real (its rpi3 legs pass). **NOT verified here:** the Pi has not booted the card (it is still in evo-x2's reader; no hardware step happened), dnsblockd's memory on a 1 GB Pi, the `rpi3-image`, `rpi3-bootstrap-image` and `deploy-rpi3` apps (never run), the `PATH` export I added to the deploy probe (written from reasoning about non-interactive sshd, not from a run), no full flake check and no BuildFlow lane after this session's small edits, no docs and no TODO harvest: the owner ordered report-then-wait.

## Context

- Sessions 1 and 2: reports `2026-12-04_01-05` and `2026-12-04_05-18`. At the end of session 2 the card was unflashed, six files sat staged in the worktree `~/.cache/rpi3/wt` (base `42a7e8165`), and three questions were open (g1 backup, g2 hardware, g3 crush on the Pi).
- Box state at resume (07:55): same boot `9d597963…`, load 146, IO PSI some 40 %, memory-emergency guard tripping zone 6 every 30 s with nothing pausable (movers: `overview.service`, another session's scope). At report time (11:53): load 131, IO PSI some avg10 79 %. `sudo -n` works in this session. No reboot.
- Wall clock is the dominant cost: 40 minutes passed between two consecutive commands of mine (08:08 to 08:48, the later one being a 9-second `nix fmt`), and two hours between the end of the flash (09:50:48) and my next command (11:53).

## a) FULLY DONE

1. **Gate collected.** `~/.cache/rpi3/flake-check.rc` = `rc=0`, `flake-check.log` ends `all checks passed!`: `nix flake check --no-build --all-systems` in the worktree ran 05:08:28 to 05:42:59 (34 min 31 s, 1196 lines, no `error` line). It covers the six files as they were before this session's wording edits.
2. **The whole-card backup finished by itself and is complete.** The guard resumed the `dd`; `backup-card.log`: `31914983424 bytes (32 GB, 30 GiB) copied, 8500.97 s, 3.8 MB/s` (average including the pause), `done 07:30:20`, sha256 `8e0fcd71b618bd5f1b5fd7f5d69d23372a4f8d6ae0db65e251239246316f2945`, `rc=0`. File `~/.cache/systemnix-forensics/rpi3-card-2026-12-03/card-full-20261204.img` (root-owned, 3.2 GB on disk, sparse) plus its `.sha256`. Cross-checked against the live card before the write: equal size (31,914,983,424 bytes), first-sector sha256 prefix `6739bb58ee51eaed` on both, partition-2 ext4 superblock prefix `5f70bf18a0860070` on both. That settles g1 by events.
3. **Boot chain read back again from the image** (read-only loop mounts, `grep -c rpi3-inspect /proc/mounts` = 0 afterwards), because a wrong guess costs a round trip through the owner's hands:
   - Firmware partition (48 entries): `bootcode.bin`, `start4.elf`, `fixup4.dat` (and the cd, db, x variants), `u-boot.bin`, 28 DTBs, 386 overlays. `config.txt`: `arm_64bit=1`, `kernel=u-boot.bin`, `enable_uart=1`. (The `dtoverlay=vc4-kms-v3d` line is followed by an empty `dtoverlay=` under `[all]`, nixos-hardware's default: no overlay applies on a Pi 3. GPU only, irrelevant for DNS.)
   - `extlinux.conf` sits on the root partition at `/boot/extlinux/` and names `../nixos/<hash>-Image` and `../nixos/<hash>-initrd`: `/boot/nixos/` holds both copies (45,005,312 and 27,950,734 bytes), and `cmp` finds each byte-identical to the store kernel and initrd. `APPEND init=/nix/store/rjmh5gvr…/init … root=fstab`.
   - Root ext4: label `NIXOS_SD`, state clean, 630197 blocks, features `64bit flex_bg metadata_csum_seed sparse_super large_file huge_file dir_nlink extra_isize metadata_csum orphan_file`.
   - Root SSH in the bootstrap is not secret-gated: `users.users.root.openssh.authorizedKeys.keys` are the two public keys of `nix-ssh-config`, `PermitRootLogin prohibit-password` (`platforms/nixos/rpi3/default.nix`).
4. **The reader accepts the read-back mode:** `sudo -n dd if=/dev/mmcblk0 bs=4M count=1 iflag=direct` returns 4,194,304 bytes, so the script's O_DIRECT verification cannot fail for lack of support on this reader.
5. **Small fixes, in the worktree first** (`platforms/nixos/rpi3/default.nix`, `tests/test-dns-blocker-render.nix`, `scripts/rpi3-flash.sh`, `scripts/rpi3-deploy.sh`): the flash script's directory mode now also finds `<dir>/sd-image/*.img` (the layout of a store output from `system.build.sdImage`); the unmeasured "hours" claim is reworded in the comment ("never run here, so its cost is unmeasured"; the cross build's 75 min stay, that was measured) and in the test message; the deploy probe exports `PATH` so its `systemctl` and `dig` do not depend on what a non-interactive sshd hands out. Verified: `nix-instantiate --parse` clean for both `.nix` files, `bash -n` clean for both scripts, `shellcheck -S style` clean, `nix fmt -- <4 paths> --fail-on-change` "formatted 4 files (0 changed)".
6. **Dry-run with the real image**, by hand and in directory mode (`bash wt/scripts/rpi3-flash.sh /home/lars/.cache/rpi3/bootstrap --dry-run`): rc 0, image `…/nixos-rpi3-dns.img (2621132800 bytes, sha256 2db1a93ba7b8eb0d7fde045cb96eb5546753821f499bb56d594033f48e1af231)`, device `/dev/disk/by-id/mmc-SC32G_0x4dd58e97 -> /dev/mmcblk0 (SC32G, serial 0x4dd58e97, 31914983424 bytes)`. A directory without an image is refused with "no .img file … (looked there and under sd-image/); nothing was written", rc 1.
7. **The edits changed no derivation.** `nix eval --impure --raw --expr 'import /home/lars/.cache/rpi3/verify.nix'` rc 0 (09:16:52 to 09:17:10): image drv `/nix/store/s509bq0s4yd6i03r896bs4n3v7vm2a35-nixos-rpi3-dns.img.drv`, toplevel drv `53l1g3ar…`, kernel drv `i1vzrp78…`, all three as in session 2; `MemoryMax = "768M"`, `MemoryHigh = "644245094"`, `Environment = [ "GOMEMLIMIT=576MiB" "GOTRACEBACK=all" ]`; journal off, zram lz4 at 50 %, timesyncd on, failover on. Bootstrap variant: failover off, no `keepalived` unit, 0 secrets, 0 templates, no unit names `/run/secrets` or `dns-failover`.
8. **Ported to the shared tree.** Content-pin at 09:22:49: HEAD `ea75262d2`, tree clean, `git diff --stat 42a7e8165..HEAD` over my six paths empty, the two scripts absent from master. Port at 09:26:38 in one command (copy six files, `chmod +x`, `git add` of the two new scripts); `cmp` equal for all six; `.github/dependabot.yml` (BuildFlow's stray edit) left behind in the worktree. Shared-tree proof (`verify-tree.nix`, 09:38:05 to 09:38:18, rc 0): the same image drv `s509bq0s…`, same facts. The auto-commit daemon committed the six files as `d39e97f53` (6 files, 439 insertions, 8 deletions); at 11:53 they are still byte-equal to the worktree.
9. **The render fixture's rpi3 legs pass, proven for the first time.** `nix build .#checks.x86_64-linux.dns-blocker-render --no-link -L` in the worktree, 09:22:48 to 09:46:40, rc 1 with exactly 10 failure lines, every one a gateway or decrypt leg (gateway armed, gatewayEnabled phantom-option, lie-address, 64-lan-range, decrypt device scope, decrypt domains, gatewayDecrypt* phantom-option, decrypt-requires-gateway, decrypt-requires-TLS-listener, gateway asymmetry). A grep for my three messages ("memory envelope changed", "journal asymmetry changed", "no longer cross-compiled") over the log counts 0: the fixture evaluates both hosts, so evo-x2 still renders `4G` with `GOMEMLIMIT=3GiB` and rpi3-dns `768M` with `576MiB`.
10. **The app ran for real.** `nix run .#rpi3-flash -- /home/lars/.cache/rpi3/bootstrap --dry-run` built the wrapper (`dbrawa40…-rpi3-flash.drv`) and printed the same plan, rc 0 (09:43:48 to 09:44:22).
11. **The card is flashed and verified.** `nix run .#rpi3-flash -- /home/lars/.cache/rpi3/bootstrap --yes`, 09:46:48 to 09:50:48 (exactly 240 s, about 35 s of them the eval), rc 0, log `~/.cache/rpi3/flash.log`: the write of 2,621,132,800 bytes took 19.22 s into the page cache and 171.74 s with the fsync (15.3 MB/s over the whole `dd`), then `✓ flashed and verified: /dev/disk/by-id/mmc-SC32G_0x4dd58e97` (the read-back is `dd iflag=direct` from the media, sha256 compared with the image). Independent probes at 11:53, against the image: card first sector `4c22555b157376ba` = image; last image sector (5119399) `40f9e3e0885c2a8b` = image; first sector of the firmware partition (16384) `c751257612cd31a8` = image; the card's last MiB (sectors 62333904 to 62333951 of 62333952) has 0 non-zero bytes; the old MBR hash `6739bb58ee51eaed` is gone; layout `mmcblk0p1 30M vfat FIRMWARE`, `mmcblk0p2 2.4G ext4 NIXOS_SD` with the boot flag; 0 mounts. No `io-paused` file existed after the write; its 240 s wall time is consistent with an uninterrupted write (I did not sample the guard during it).

## b) PARTIALLY DONE

1. **Gating after the small edits.** Targeted proofs only (parse, shellcheck, the formatter, the rpi3 eval on both trees, the fixture build in the worktree). Not repeated after the edits: the full `nix flake check` (34 min under load) and BuildFlow's pre-commit lane. The edits were one shell loop, one `PATH` export, a comment and a message string.
2. **First boot.** The card is ready and still in evo-x2's reader. Nothing on the Pi side happened.
3. **Docs.** Nothing written. The flash script's last line ("then follow docs/services/rpi3-dns.md") points at a file that does not exist: a dangling pointer shipped in `d39e97f53`.
4. **Apps.** `rpi3-flash` ran for real (dry-run and write). `rpi3-image`, `rpi3-bootstrap-image` and `deploy-rpi3` have never run; the image was built with the `nix build '<drv>^out'` the bootstrap app wraps.
5. **Evidence directory.** The backup and the session-1 captures are there; no README says what each file is or how to restore.
6. **Worktree.** `~/.cache/rpi3/wt` still exists with everything ported; its `.github/dependabot.yml` edit is BuildFlow's, not mine.

## c) NOT STARTED

| Step of the agreed plan | Why not |
| ----------------------- | ------ |
| Card into the Pi, Ethernet, power; probes from evo-x2 (ARP, ping, `ssh-keyscan`); first-boot checks over SSH | the owner's hands; the owner was not told the card was ready until this report (d1) |
| Register the Pi's host key in `.sops.yaml`, `sops updatekeys` on `dns-failover.yaml` (sops skill not loaded in this session), `deploy-rpi3` | needs the first boot: the key exists only after it |
| Build of the full (non-bootstrap) toplevel | not attempted; from the module comments the sops recipient audit blocks it until the Pi's key is a recipient (not verified by a build) |
| "rpi3 return checklist" (queue row 3517): asymmetry pin, one forced `.53` failover to the Pi and back, `dig` parity | needs the deploy |
| Docs: `docs/services/rpi3-dns.md`, AGENTS.md (host table, routing row, app count), FEATURES.md, CHANGELOG, DOMAIN_LANGUAGE term "bootstrap image", truthful header for `systems/rpi3-dns.nix` | deferred behind the flash, then the owner ordered report-then-wait |
| Annotations of the sources whose claims failed (the 05-18 report's a6 drv label `aflp9qm…` should read `i0rg3ah6…`, session 1's "only sops dependency", FEATURES.md "not provisioned", the 2026-11-07 "rpi3 live" reports) | same |
| TODO harvest of this report's §f | **deliberately not harvested at authoring:** the owner ordered report-then-wait |
| Evidence directory README; removal of the worktree | same |

## d) TOTALLY FUCKED UP

1. **For two hours nobody knew the card was ready.** The write ended 09:50:48; my next command ran at 11:53, when this report was requested. In between my turn did not continue: I issued the wait for the flash job and the next thing I did was answer this request. Whether the wake-up came late from the harness or from the box (40 minutes between two commands earlier in this session; IO PSI some 79 % at 11:53) I cannot see from inside. Severity: high for the task, since the owner's hands were the next step and they could have been at the Pi at 09:55. Rule to write down: the "card flashed, put it in the Pi" message belongs in the same turn as the flash.
2. **One of my own probes was wrong and nearly became a false claim.** I checked "the last MiB of the card is zero" at MiB 30431. The card is 30,436.5 MiB, so that read was neither the last MiB nor aligned, and its "0 non-zero bytes" proved nothing about the last MiB. I recomputed the offset while writing this report; the corrected read (sectors 62333904 to 62333951) gives 0 non-zero bytes. Severity: low today, a false "verified" tomorrow. Same family as the AGENTS.md rule about quoting a number through an untested pipeline.
3. **I ported before the fixture's result was in.** The port landed 09:26:38, the fixture went red at 09:46:40. It turned out well (all 10 failures are gateway legs), but the order was luck, not discipline.
4. **A dangling doc pointer is on master.** The flash script's last line sends the reader to `docs/services/rpi3-dns.md`, which I had not written when the daemon committed `d39e97f53`.
5. **Session discipline skipped:** `scripts/session-start-probe.sh` was not run at session start and the NOW block of the queue was not re-read.
6. **The old card's bytes beyond the image remain** (33 non-zero bytes in the first sector past the image, sector 5119400). That is the script's documented design (it zeroes only the first and the last MiB) and harmless for the boot, but I never told the owner before the write.
7. **A scratch edit by `sed` broke a Nix file** (`tree:let` on one line) and cost one failed eval before the shared-tree proof.
8. **Tool traps, again:** a wrong path for the buildflow skill (it lives under `~/.agents/skills/`, I typed `~/.config/crush/skills/`).
9. **Inherited claims that failed or passed re-verification this session:** the fixture's "red by design" state held (10 gateway legs, nothing else); "the card was untouched" (session 2) held: its first sector still hashed `6739bb58ee51eaed` at 08:3x; "the whole-card backup is a paused partial file" (session 2) was overtaken by events: it completed at 07:30:20.
10. **The box** (not mine, but it set the pace): load 131 to 146, IO PSI some up to 79 %, 40 minutes between two commands, a 34-minute `nix flake check`.

## e) WHAT WE SHOULD IMPROVE

### Self-review

- **What did you forget?** To tell the owner the card was ready (the only thing they were waiting for). The runbook the script points to. The TODO harvest and the AGENTS.md lessons (the guard check before a multi-GB copy; headless agent jobs are pausable drivers). The README for the evidence directory. The annotation of the 05-18 report's a6 label. The session-start probe. A watcher that would have caught the Pi coming up. That "last MiB" needs an offset computed from the device size, not a round number.
- **What could you have done better?** Flash first and report in the same turn: the image was inspected, the backup was complete and the dry-run had passed by 08:53; the flash came at 09:46, after a port, two proof evals and a fixture build that none of the write depended on. Verify the offset of a probe before trusting its zero. Read the fixture before the port, not in parallel with it.
- **What could you still improve?** Everything in (f). The highest-value ones: the first-boot handover (f1 to f3), the runbook (f7), the docs sweep (f8), the AGENTS.md lessons (f10).
- **Did you lie to me?** Not on purpose. One statement was wrong before I caught it (the last-MiB probe, d2). "Flashed and verified" is backed by the script's media read-back and by four independent probes, not by the exit code. "The legs pass" is backed by an exhaustive capture of the fixture's failure lines (10, all gateway), not by `head`.
- **Ghost systems.** `nixosConfigurations.rpi3-dns` is now: a flashed, unbooted card; a bootstrap variant that exists in `apps.nix` and in my scratch `verify-tree.nix` with nothing in the repo saying why it strips three services; three apps never run. Value of integrating: DNS redundancy and a second box that outlives evo-x2 freezes.
- **Scope creep.** None beyond session 2's. This session added one `PATH` export to the deploy probe (my judgement, untested).
- **Split brains.** Unchanged from session 2, plus: the old card's full copy lives root-owned under `~/.cache` on the QLC root with no README, and the card itself now carries the old filesystem beyond the image.
- **Tests.** Executed: parse, shellcheck, formatter, the rpi3 proof eval on both trees, the fixture build, two read-only inspections of the image, the dry-run by hand and through the app, refusal paths, the write with media read-back, four independent probes after the write. Not executed: anything on the Pi, three apps, a full flake check or BuildFlow lane after the edits, `docs-gates`.

### Process and design improvements

| Problem | Impact | Fix |
| ------- | ------ | --- |
| The result the owner waits for is reported in a later turn | two idle hours at the hardware | finish the irreversible step early and say so in the same turn; keep the port and the proof evals after it unless the write depends on them |
| A probe's offset is guessed | a false "verified" | compute every offset from the device size in the command that prints the claim |
| The script points at a runbook that does not exist | a dead end for the next reader | write `docs/services/rpi3-dns.md` (f7) before the next flash |
| Old bytes beyond the image stay on a handed-over card | none for the boot; a hygiene question | keep as is (documented), or add `--wipe` that zeroes the whole card (~30 min at 15 MB/s) |
| No watcher for the Pi's first boot | the owner has to come back and say "it is in" | a bounded poller for ARP at `.151` / the Pi's MAC that reports when the Pi is up |

## f) Things to get done next (ranked; 1 to 13 are the rest of this task, 14 onward is backlog)

| # | Task | Impact | Effort | Category |
| - | ---- | ------ | ------ | -------- |
| 1 | Card out of evo-x2's reader, into the Pi, Ethernet, a 2.5 A supply; allow 10 minutes for the root expansion (owner) | Critical | S | Feature |
| 2 | First-boot probes from evo-x2: ARP entry for `.151` with the Pi's MAC `b8:27:eb:4e:4f:53`, ping, `ssh-keyscan`; accept the new host key after the MAC check (trust on first use) and record its fingerprint | Critical | S | Feature |
| 3 | First-boot checks over SSH: `timedatectl`, `free -m`, `swapon --show`, `ip -s link show eth0`, `systemctl --failed`, `df -h /` (expanded to 29.7G), sshd journal, "Apply Kernel Variables", smsc95xx register/unregister counts | Critical | S | Bug |
| 4 | Register the Pi's host key in `.sops.yaml` (sops skill first), `sops updatekeys` on `dns-failover.yaml`, prove `sops-recipient-audit` green | High | M | Feature |
| 5 | Build the full toplevel and deploy with `nix run .#deploy-rpi3`; confirm `journal_enabled: false`, the memory envelope, keepalived BACKUP, `dig` parity | High | M | Feature |
| 6 | Return checklist (queue row 3517): asymmetry pin, one forced `.53` failover to the Pi and back, `dig` parity on both; tick the rpi3 rows in queue and libraries in one tool call | High | M | Quality |
| 7 | Write `docs/services/rpi3-dns.md`: role, two-phase bring-up (bootstrap image, key registration, deploy), cross-built kernel and U-Boot, static firmware partition, clock design, memory envelope, journal off, flash and restore procedure, hardware history, evidence paths | High | S | Documentation |
| 8 | Docs sweep: AGENTS.md (host table row, routing row, app count: `nix eval .#apps.x86_64-linux --apply builtins.attrNames`), FEATURES.md row, CHANGELOG, DOMAIN_LANGUAGE term "bootstrap image", truthful header for `systems/rpi3-dns.nix` | High | S | Documentation |
| 9 | AGENTS.md session-discipline lessons: read `/var/lib/memory-emergency-guard/` and IO PSI before any multi-GB copy; headless agent jobs are pausable drivers; under this load a command round trip takes up to 40 minutes, so report the result the owner waits for in the turn that produces it | High | S | Documentation |
| 10 | Annotate the sources whose claims failed: the 05-18 report's a6 drv label (`aflp9qm…` -> `i0rg3ah6…`), session 1's "only sops dependency", FEATURES.md "not provisioned", the 2026-11-07 "rpi3 live" reports | Medium | S | Documentation |
| 11 | Evidence directory README (`~/.cache/systemnix-forensics/rpi3-card-2026-12-03/`): what each file is, card identity, backup sha256, restore command (`dd` the image back); give the root-owned file to `lars`; decide its long-term home | Medium | S | Cleanup |
| 12 | Harvest this report's §f under the intake control (at most 3 new rows; read the NOW block first) | Medium | S | Documentation |
| 13 | Remove the worktree `~/.cache/rpi3/wt` (everything is ported); keep `~/.cache/rpi3/bootstrap` as the GC root of the flashed image until the Pi runs its own config | Low | S | Cleanup |
| 14 | Measure dnsblockd on the Pi against the 768M / 576MiB envelope; adjust `memoryMax` | High | S | Bug |
| 15 | Keep eth0 stability on record for the first 24 h; if it recurs: power supply or cable (session 64, 2026-05-20) | High | S | Bug |
| 16 | Confirm dnsblockd's DoT forwarders recover after the first clock jump on the Pi | Medium | S | Bug |
| 17 | Check the old "Failed to start Apply Kernel Variables" defect on the first boot | Medium | S | Bug |
| 18 | Decide crush, home-manager and the daily timer on the Pi (g2) | Medium | S | Decision |
| 19 | Decide firmware and U-Boot updates (g3) | Medium | S | Decision |
| 20 | Decide tracking on the SD card: `tracking.db` is still written with the journal off | Medium | S | Decision |
| 21 | Decide about the old card's bytes beyond the image: keep (harmless) or a `--wipe` mode | Low | S | Decision |
| 22 | Run `rpi3-bootstrap-image`, `rpi3-image` and `deploy-rpi3` for real once each (deploy is f5) | Medium | S | Quality |
| 23 | rpi3-only green check carrying the parity, journal, memory and kernel legs out of the red-by-design fixture | Medium | S | Quality |
| 24 | Selftest for `rpi3-flash.sh` (by-id fixture tree: DAS disk, SSD, mounted card, swapped card, two cards, too-small card) wired as a check | Medium | M | Quality |
| 25 | Move the image inspection into `scripts/` with a selftest (the two scratch inspectors are the base: `kernel=` line, bootloader file, `start4.elf`, `/boot/nixos` kernel and initrd copies equal to the store, fstab labels) | Medium | S | Quality |
| 26 | Slim the Pi closure: the 496 MB nixpkgs source, python3 134 MB, the all-hardware initrd (123 modules) | Medium | M | Feature |
| 27 | VM test for the bootstrap image contract: no secret needed at first activation, no `keepalived` unit | Medium | L | Quality |
| 28 | Record cross-building a host's kernel and U-Boot from x86_64 in `docs/agents/nix-flakes.md` | Medium | S | Documentation |
| 29 | The fixture's 10 red gateway legs: confirm they are the rows 254 / 485 set, or file what is missing | Medium | S | Quality |
| 30 | `rpi3-deploy.sh`: prove the `PATH` export against a real sshd; name the cause when the read-back itself fails (`dd ... || true` turns it into a hash mismatch) | Low | S | Quality |
| 31 | Existing rows: "Make rpi3-dns.home.lan resolve to the rpi3"; "rpi3-dns external emergency-mode alarm"; "Gateway-degraded posture signal"; "Second VPN nameserver 192.168.1.151"; "rpi3 netbird enrollment"; "Per-host §11 vendorHash gate (rpi3-dns + darwin parity)"; Gatus check for `192.168.1.151` | High | M | Feature |
| 32 | BuildFlow's `dependabot-auto-configure` wants a `gomod` entry for `/pkgs/nix-import-lint` in `.github/dependabot.yml`: land it or record a deliberate non-fix | Low | S | Quality |
| 33 | `docs-gates` on the shared tree after the docs change | Low | S | Quality |
| 34 | Evidence hygiene: the absolute-symlink copies under `etc/` of the evidence directory resolve to evo-x2's files | Low | S | Cleanup |
| 35 | Time source: evo-x2 as LAN NTP server so the Pi syncs without WAN (ROADMAP); confirm the clock file restores a sane time after reboot | Low | S | Feature |
| 36 | `allowlistBackup` is off on pool-less hosts: manual unblocks made on the Pi are lost at redeploy; document or accept | Low | S | Documentation |
| 37 | HTML plan in `docs/planning/` for the rest of the bring-up, or a recorded decision that the todo list is enough | Low | S | Documentation |

## g) Questions I cannot answer myself

1. **When do you put the card in the Pi, and with which power supply and cable?** The card is flashed and sits in evo-x2's reader; it needs your hands, Ethernet and power. Session 64 (2026-05-20) diagnosed an undervoltage on this Pi, and the old card's journal shows the Ethernet chip leaving the USB bus in every boot. Do you have a second, branded card if the SC32G hangs again? No command from here can see the hardware.
2. **Does the Pi stay a crush host?** The config installs crush (97 MB on the card), a home-manager tree for root and a daily provider-update timer on a 1 GB box whose header says "DNS failover + sops only". Keep, or strip to DNS and sops before the first real deploy (smaller closure to copy, less to wear)? If you say nothing I keep it as written.
3. **How should firmware and U-Boot updates reach the Pi?** Today the firmware partition is static (`hardware.raspberry-pi.firmware.enable` is off, `/boot/firmware` is `nofail,noauto`): every firmware or U-Boot update means a reflash, a new host key and a new key registration. The alternative is mounting the partition and enabling the firmware activation script, so a deploy updates it at the cost of a write to the SD card per change. Which do you want? What I tried: reading nixos-hardware's firmware module and the image's fstab; the trade-off is a policy choice, not a fact I can look up.
