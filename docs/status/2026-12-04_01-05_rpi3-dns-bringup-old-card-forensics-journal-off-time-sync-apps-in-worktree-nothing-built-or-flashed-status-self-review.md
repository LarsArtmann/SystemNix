# rpi3-dns bring-up, session 1: old card forensics, journal-off + time sync + four apps written in a worktree, nothing built or flashed

**Scope line.** Report time `date`: 2026-12-04 01:05:14 CET. Shared tree `git rev-parse --short HEAD` at report time: `9a1d2db3f` (it was `7db8ef1cc` when the session started and `d46ed0633` when the detached worktree was cut; 17 daemon commits by other sessions landed in between). All new code of this session lives ONLY in the detached worktree `~/.cache/rpi3/wt` (base `d46ed0633`): uncommitted, unported, unbuilt. **Verified here** (command and result are in the sections): the Pi's live state on the wire, the sops recipient gap, an eval plus dry-run of today's image, a read-only forensic capture of the SD card the owner plugged in, the NTP candidates, and parse/shellcheck of the six written files. **NOT verified here:** every eval of my own changes (the one eval that covers them was still running at report time, 44 minutes in, PID 2881347), the formatter, the pre-commit gates, both new scripts at runtime (never executed, not even in help mode), that dnsblockd accepts `journal_enabled: false` while tracking is on (read from the option name only, upstream source not read), that `pkgs.udev` and `pkgs.nixos-rebuild` exist in the pinned nixpkgs, that dnsblockd with 4.3 M blocked domains fits a Pi 3 with 1 GB RAM (never checked anywhere in the repo), and anything about the hardware beyond what the old card's journal says. The owner ordered stop-and-wait at this point, so nothing below the flash step was attempted.

## Context

- Owner: "I have a PI3 here that is not setup. How can we make it work together?", then "SD card is plugged in", then "Okay for now" to my recommendation to turn dnsblockd's write-ahead journal off on the Pi.
- The repo has carried host `rpi3-dns` (`systems/rpi3-dns.nix`, `platforms/nixos/rpi3/default.nix`) since April 2026: dnsblockd + keepalived, static `192.168.1.151`, backup for the DNS address `192.168.1.53` (priority 50 against evo-x2's 100). `scripts/deploy.sh` has no rpi3 path and no app could build, flash or redeploy it.
- Box state all session: IO PSI "some" between 27 % and 72 %, three foreign `nix build .#nixosConfigurations.evo-x2…toplevel --keep-going` runs plus negative-test evals from other sessions; `MemAvailable` 21 to 67 GB. `scripts/session-start-probe.sh`: 3584 open queue rows (2458 ready), net +30 in 7 days, WARN "the tq read model trails the journal by 21319 facts". `sudo -n true` works in this session (rc 0).

## a) FULLY DONE

Nothing here is a repo change (none was committed, by harness rule). These are investigation results, each with its evidence.

1. **Live state of the Pi's address and the DNS VIP (22:40, shared tree).** `ping -c 2 -W 1 192.168.1.151`: 100 % loss; `/dev/tcp/192.168.1.151/22`: "No route to host"; `/proc/net/arp`: entry with zero MAC (incomplete). `dig +short example.com @192.168.1.53`: `104.20.23.154`, `172.66.147.243` (truth, not the gateway lie). `getent hosts rpi3-dns.home.lan this-does-not-exist-xyz.home.lan`: both `192.168.1.150` (the wildcard; confirms queue row "Make rpi3-dns.home.lan resolve to the rpi3").
2. **The sops recipient gap is real.** `.sops.yaml`: the `rpi3-dns` age key line is a comment (`# - &rpi3-dns age1<KEY>`), `dns-failover.yaml` names one recipient (`age133ckftly…`). A first boot with DNS failover on cannot read the VRRP password.
3. **Today's tree still produces an image.** `nix eval --raw .#nixosConfigurations.rpi3-dns.config.system.build.sdImage.drvPath` on the shared tree at `7db8ef1cc` (with another session's dirty `flake.lock`): rc 0 in 1m19s, `/nix/store/iprdp4laaq3savs09kp8b4pdlwgypdyc-nixos-rpi3-dns.img.drv`. `nix-store --realise --dry-run` on that drv: "these 225 derivations will be built", "these 161 paths will be fetched (1.1 GiB download, 2.4 GiB unpacked)". Nothing was built.
4. **Forensic capture of the inserted SD card, read-only.** Device `/dev/disk/by-id/mmc-SC32G_0x4dd58e97` (`/dev/mmcblk0`, 29.7G, udev `ID_DRIVE_FLASH_SD=1`, `ID_NAME=SC32G`), partitions `FIRMWARE` (30M vfat) and `NIXOS_SD` (29.7G ext4). Mounted with `ro,noload` (root) and `ro` (firmware), copied, unmounted; `rg -c 'rpi3-inspect|mmcblk' /proc/mounts` = 0 afterwards. Evidence (53 MB): `~/.cache/systemnix-forensics/rpi3-card-2026-12-03/` (`journal/`, `fw/config.txt`, `fw/listing.txt`, `etc/card-etc-listing.txt`, `var-lib-listing.txt`, `timesync-listing.txt`, old host public keys under `etc/`). The card was NOT written.
5. **What the card says** (`journalctl -D <evidence>/journal`, 9097 lines, 7 files of which 5 are `.journal~` unclean closes):
   - Raspberry Pi 3 Model B Rev 1.2, kernel 6.12.75, hostname `rpi3-dns`, image `…-nixos-system-rpi3-dns-sd-card-26.05.20260423.01fbdee`, generation 1 of 1 (never redeployed), 761 store entries. That image ran **unbound** + keepalived, not dnsblockd. Boot chain: `config.txt` `[pi3] kernel=u-boot-rpi3.bin`, `arm_64bit=1`, `enable_uart=1`.
   - **The clock was never right.** All four boots start at `2026-03-17 20:55:53 CET` (the firmware build date; the Pi has no RTC). `/var/lib/systemd/timesync/clock` is 0 bytes. timesyncd logged "Network configuration changed, trying to establish connection." 194 times and never "Contacted time server".
   - **Boots** (`--list-boots`): -3 → 2026-03-22 12:56; -2 → 2026-04-16 15:31; -1 → 2026-04-16 20:12; 0 → 2026-04-18 03:25 (all clock-derived). Roughly 95 days of power-on time in total; the real dates are not recoverable from this card.
   - **Ethernet dropped off the USB bus in every boot** (smsc95xx is USB on a Pi 3 B): `register` 1/5/3/5, `unregister` 0/2/1/2, `Link is Up` 0/1/1/0 for boots -3/-2/-1/0; first boot: "Timed out waiting for device /sys/subsystem/net/devices/eth0", "Failed to start Networking Setup", keepalived "(VI_DNS): entering FAULT state (interface eth0 down)".
   - **The last boot ends in an SD-card hang:** kernel "blocked for more than 120 seconds" in `mmc_rescan` / `mmc_sd_detect` / `__mmc_claim_host` (hung-task lines 9/10/0/3 per boot); consecutive lines of one report carry timestamps minutes apart. The kernel tagged the card `mmcblk0: mmc0:e624 SC32G 29.7 GiB (quirks 0x00004000)`.
   - **Nobody ever logged in:** zero "Accepted publickey" lines in all boots.
   - `dumpe2fs -h`: state clean, lifetime writes 4634 MB, 6887213 of 7782016 blocks free. `e2fsck -fn` rc 0, no errors reported, but it ran while the partition was still mounted read-only, so journal recovery was skipped; no check on the unmounted partition was run.
6. **NTP candidates for a Pi without DNS at boot.** Probe with a 48-byte mode-3 packet from evo-x2 (23:13): `162.159.200.1` stratum 3, `162.159.200.123` stratum 3, `216.239.35.0` stratum 1, `194.146.251.102` stratum 1, `129.70.132.36` stratum 2 answer; `9.9.9.9`, `149.112.112.112` and `192.168.1.1` do not answer on UDP 123. evo-x2 itself syncs through `194.146.251.102 (0.nixos.pool.ntp.org)` (`timedatectl timesync-status`). The first three answering addresses are now in the worktree's `networking.timeServers` for rpi3-dns.
7. **Six files written in the worktree** (`git -C ~/.cache/rpi3/wt status --short`: 4 modified, 2 untracked), each parse-checked in the same step as the edit: `nix-instantiate --parse` OK for all four `.nix` files; `bash -n` OK and `shellcheck -S style` without findings for both scripts.

| File | Change |
| ---- | ------ |
| `modules/nixos/services/dns-blocker.nix` | new option `services.dns-blocker.journal.enable` (bool, default `true`, described); YAML renders `journal_enabled = cfg.journal.enable`; trackingMode description no longer claims the WAL is "pinned" |
| `platforms/nixos/rpi3/default.nix` | `journal.enable = false` (owner decision 2026-12-03); `networking.timeServers = [ "162.159.200.1" "162.159.200.123" "216.239.35.0" ]` |
| `tests/test-dns-blocker-render.nix` | new eval leg: `!rpi3…journal.enable && evox2…journal.enable`; header item 5 and the NO_TRACK message reworded to stay true |
| `flake/parts/apps.nix` | helper `mkSdImageApp` (bakes the image's `drvPath`, runs `nix build "<drv>^out"`), `rpi3Bootstrap = rpi3.extendModules { services.dns-failover.enable = lib.mkForce false; }`, apps `rpi3-image`, `rpi3-bootstrap-image`, `rpi3-flash`, `deploy-rpi3` |
| `scripts/rpi3-flash.sh` (new) | self-elevating flasher: target must report `ID_DRIVE_FLASH_SD=1`, whole disk, no mounted partition, no swap, not smaller than the image; `--yes` needed without a TTY; `dd … conv=fsync`; sha256 read-back of the written bytes |
| `scripts/rpi3-deploy.sh` (new) | `nixos-rebuild <action> --flake .#rpi3-dns --target-host root@<networking.local.piIP> --build-host localhost --no-write-lock-file` plus a post-switch probe (unit states, resolver, local answer, NTP sync) |

## b) PARTIALLY DONE

1. **Proof of the journal asymmetry and of the bootstrap variant.** Helper `~/.cache/rpi3/legs.nix` evaluates the render test's checks plus `rpi3-dns.extendModules { services.dns-failover.enable = mkForce false; }` and reports failover off, no `keepalived` unit, empty `sops.secrets` / `sops.templates`, and which units or activation scripts still name `/run/secrets` or `dns-failover-env`. Three runs: attempt 1 died in 0.1 s on my syntax error; attempt 2 failed after the heavy part on `s.text` of a string activation script; attempt 3 (fixed) started 00:21 and was **still running at 01:05** (`legs.err` still growing). Expected even when it finishes: the fixture is red by design on its gateway legs (queue rows 254, 485), so the verdict is "my journal leg passes and no other failure is new". Blocker: the fixture evaluates several full evo-x2 module fixpoints (its `extendModules` legs) on a box at 30-70 % IO PSI. Effort to close: S once the job returns; cheaper re-run = rpi3-only evals.
2. **Apps for build, flash and redeploy (plan step 1).** Written, parse clean. Open: never evaluated (`pkgs.udev`, `pkgs.nixos-rebuild`, `lib.mkForce` inside flake-parts `perSystem`, the `drvPath^out` bake), never formatted with the repo formatter, never run. Blocker: none but time; effort S (eval) + M (first real run).
3. **Flash script (plan step 3).** Written, shellcheck clean. Open: never executed; there is no plan-only mode, so its first run would be the destructive one. Effort S (add `--dry-run`, run it against the real card).
4. **Porting to the shared tree.** Not done. The worktree base `d46ed0633` is behind master `9a1d2db3f`; `modules/nixos/services/dns-blocker.nix` and `flake/parts/apps.nix` may have moved under me. Effort S (rebase the six files, copy atomically, re-parse).

## c) NOT STARTED

| Step of the agreed plan | Why not |
| ---- | ---- |
| 2. Build the bootstrap image | waiting on a calm box and on the port; never started |
| 3. Flash | needs the image |
| 4. First boot (owner: Ethernet, power) | needs the flash |
| 5. Register the Pi's age key in `.sops.yaml`, re-encrypt `dns-failover.yaml` (sops skill not yet loaded), `deploy-rpi3` | needs the first boot |
| 6. "rpi3 return checklist": resolver asymmetry, one forced `.53` failover to the Pi and back, `dig` parity | needs the deploy |
| Docs: `docs/services/rpi3-dns.md` runbook, AGENTS.md routing row, AGENTS.md "all 19 apps" (the tree defines 23 before my four), FEATURES.md "hardware not provisioned" / "Planned" rows, CHANGELOG entry | deferred behind the flash |
| TODO harvest of this report's §f | **deliberately not harvested at authoring:** the owner ordered stop-and-wait mid-execution; items 1-12 of §f are the remaining steps of this very task and get executed or harvested when work resumes, the rest are candidates for at most three new rows under the intake control |

## d) TOTALLY FUCKED UP

1. **Two hours twenty-five minutes after "SD card is plugged in" the card is still unflashed.** Severity: this is the task. Root cause: my sequencing. I spent the window on forensics, probes, a module option, test legs, two apps and two scripts, and launched a fourth heavy eval on a box that was already running three foreign toplevel builds. The shortest safe path to a flash needed none of that: one impure `extendModules` build plus a careful `dd`. Mitigation: none needed for the card (untouched); the fix is order of work, see (e).
2. **I told the owner "Never provisioned" (first answer) and "assuming a blank card".** Both are wrong. The card holds a SystemNix image that ran for roughly 95 days across four boots. I repeated a repo record (FEATURES.md "hardware not provisioned", status reports of April and May) as a fact about the world and did not qualify it; the card's journal is the evidence against it. The repo's record is stale, not the card.
3. **The mount inspection read evo-x2's own files as the card's.** `cat $R/etc/hostname` and `cat $R/etc/fstab` follow absolute symlinks (`/etc/static/…`) into the inspecting host and returned `evo-x2`, evo-x2's fstab and "NixOS 27.05". I caught it when the journal showed hostname `rpi3-dns`, before writing a conclusion. Residue: the evidence directory still holds `etc/hostname`, `etc/fstab`, `etc/os-release`-era copies that are those absolute symlinks; a later reader gets evo-x2's files from them.
4. **Two invalid NTP probes produced "no NTP server answers from this LAN".** 24 bytes and mode 4 instead of 48 bytes and mode 3. I escalated to a root probe and a firewall grep before checking the probe; the firewall grep ran `nft` at a path that does not exist with stderr discarded and printed nothing, which I could have read as "no rules". Corrected by validating the packet against the server evo-x2 itself uses.
5. **Two evidence-copy scripts aborted half way** (my typos: `$R/etc/fstab` for `$R/root/etc/fstab`, `$R$T` for `$R/root$T`, under `set -eu`). No damage: both mounts were read-only and the third attempt unmounted cleanly.
6. **My verification job is the slowest thing I started and it is still running at report time.** PID 2881347, started 00:21. It evaluates the whole render fixture (evo-x2 several times) to prove one option value on rpi3. I did not kill it before writing this report; its result is unknown.
7. **All new work is outside the repo.** Six files in `~/.cache/rpi3/wt`, nothing staged or committed in master, no backup beyond that directory. If the worktree is lost the work is re-done from this report's table in (a) item 7.
8. **Inherited claim that failed re-verification:** the 2026-11-07 reports describe rpi3 as live at 23:28 that night and dead by 01:0x. This card cannot support that: its clock never left the firmware date, nobody ever logged in, and its last boot ends in an SD hang. Either another card or Pi was meant, or the "live-verified" rested on the VIP `.53` answering (which evo-x2 serves). Not annotated at the source; I cannot decide which from here.
9. **Dry-run summary bug (caught, no effect):** my first count line printed "to build: 386 / to fetch: 386"; the header lines (225 / 161) are the true figures and are the ones I quoted.

## e) WHAT WE SHOULD IMPROVE

### Self-review

- **What did you forget?** The card. Also: the formatter, the hook gates, the docs, the load check before an eval, that a flash script with no dry-run mode gets its first run on real hardware, that a 1 GB Pi must hold dnsblockd's 4.3 M entry mapping (nobody has measured that), that `tracking.db` still writes to the SD card after the journal is off, and that master would move 17 commits while I worked in a worktree.
- **What is stupid that we do anyway?** A host definition that existed for eight months with no way in the repo to build, flash or deploy it (a ghost system, see below). A header comment that says "Minimal NixOS image: DNS failover + sops only" over a config that installs crush, a home-manager tree for root and a daily provider-update timer. A machine without RTC whose only time source needs DNS through its own DoT forwarders. Status docs that said "not provisioned" while the image ran for months. A test fixture that needs several full evo-x2 fixpoints to pin option values.
- **What could you have done better?** Critical path first: read the card's partition table (one `lsblk`), build the bootstrap image with the documented impure `extendModules` expression, flash with a script whose every check runs in a plan pass first, hand off the boot, and write the apps and docs while the Pi boots. Prove my own legs with rpi3-only evals instead of the whole fixture. Check `pgrep -af 'nix (build|eval)'` and `/proc/pressure/io` before each eval, as AGENTS.md prescribes for flakes checks.
- **What could you still improve?** Everything in (f) items 1 to 12, in that order.
- **Did you lie to me?** Not on purpose, and one statement was false: "Never provisioned", plus the "blank card" assumption that I did flag as an assumption. Everything else in the first answer was a probe result from that minute. The "unmounted" claim in this report is backed by a grep of `/proc/mounts`, not by the unmount's exit code.
- **Ghost systems.** `nixosConfigurations.rpi3-dns` itself: a complete, test-pinned host that no repo command could ever put on a card. Value of integrating it: DNS redundancy and a second box that survives evo-x2 freezes (two freeze-ledger events in five days, #67 and #68). The four apps are the integration; they are written, not landed.
- **Scope creep.** Yes. The module option, the test leg and the time servers were forced by the owner's decision and by the card's evidence. The four apps and two scripts were my choice of "proper" over "tonight".
- **Did we remove something useful?** Nothing was removed. The card will lose its old host key and state at the first flash; the public key (ends `pflHJjH2uU+Z`) and the journals are in the evidence directory.
- **Split brains.** (1) The Pi's address lives in `networking.local.piIP` and again as the literal `192.168.1.151` in `platforms/common/dns-resolver.nix` fallbacks; my deploy script reads the option. (2) FEATURES.md against the world ("not provisioned"). (3) The 2026-11-07 "rpi3 was live" narrative against the card. (4) The rpi3 header comment ("DNS failover + sops only") against the config (crush, home-manager). (5) New: the bootstrap variant exists only as code in `apps.nix`; nothing documents why it exists until the runbook is written.
- **Tests.** Zero executed for my changes: the eval leg in flight, no formatter, no hook run, scripts never run. The repo's own standard for a script like `rpi3-flash.sh` is a `selftest` with fixtures wired as a check (as `pre-vacuum-gate-selftest`, `sops-predeploy-selftest`); mine has none.
- **Re-verification of inherited claims.** "Hardware not provisioned" failed. "rpi3 live on 2026-11-07" failed. "`.53` is served by evo-x2 alone today" held. The sops gap held. Fix forward: annotate the two sources when work resumes.

### Process and design improvements

| Problem | Impact | Fix |
| ---- | ---- | ---- |
| No "flash first" path for a headless host | the owner plugged a card and waited two hours without a result | keep the bootstrap image build as a one-line documented command (runbook) that needs no repo change, independent of the apps |
| Destructive script without a plan mode | first run of `rpi3-flash.sh` would be the real write | add `--dry-run` that runs every check and prints device, image and sizes; make the real run print the same plan |
| Heavy evals launched without a load check | 44-minute eval on a shared box | gate evals like deploys: `pgrep` for foreign builds plus IO PSI before starting; prefer rpi3-only evals for rpi3-only legs |
| Render fixture evaluates evo-x2 several times | minutes per run, hours under load | move the rpi3 parity legs (and the journal leg) into an rpi3-only check; queue row 485 proposes the same for the tracking legs |
| No time-source design for the RTC-less Pi | wrong clock for the card's whole life | landed in worktree: NTP by IP literal; still open: confirm sync on first boot and a clock restore after reboot |
| Absolute symlinks in a mounted foreign root resolve against the host | wrong readings, already once | when inspecting a NixOS root, read through `<root>/nix/store/<etc-derivation>/etc/…` or `chroot`; add the line to `docs/agents/storage.md` |
| Probe validity | two false "no reply" rounds | the standing AGENTS.md rule (validate one known value through the pipeline) applies to hand-written packets too: 48 bytes, mode 3, control server first |
| Evidence directory with misleading symlink copies | a later reader quotes evo-x2's fstab | replace the three symlinks with the card's real content (card still unflashed) or delete them and say so in a README |

## f) Things to get done next (ranked; 1-12 are the rest of this task, 13 onward is backlog and brainstorm)

| # | Task | Impact | Effort | Category |
| ---- | ---- | ---- | ---- | ---- |
| 1 | Collect the in-flight eval (`~/.cache/rpi3/legs.json`) or kill PID 2881347 and re-prove with rpi3-only evals: journal asymmetry leg, bootstrap has failover off, no `keepalived`, empty sops sets, no unit naming `/run/secrets` | Critical | S | Quality |
| 2 | Rebase the six worktree files onto master, run `nix fmt -- <paths>`, shellcheck, `nix flake check --no-build --all-systems` from the worktree (hook-equivalent), copy atomically into the shared tree | Critical | M | Quality |
| 3 | Add `--dry-run` to `scripts/rpi3-flash.sh` and run it against `mmc-SC32G_0x4dd58e97` | Critical | S | Bug |
| 4 | Build the bootstrap image from the worktree in a calm window; inspect it before flashing (firmware `config.txt`, root label, `hostname`, no keepalived unit) with `mtools` / `debugfs` | Critical | M | Feature |
| 5 | Flash with read-back; hand off: Ethernet cable, power on | Critical | S | Feature |
| 6 | First boot checks over SSH: `timedatectl` (NTP synced), `192.168.1.151` answers on 53, eth0 link stable for 10 min, dnsblockd memory on the 1 GB Pi (`systemctl status dnsblockd`, `free -m`), root partition expanded | Critical | S | Bug |
| 7 | Read the Pi's new host public key, register it in `.sops.yaml`, re-encrypt `dns-failover.yaml` through the sops skill, prove the recipient audit is happy, write a render-fixture leg for the recipient | High | M | Feature |
| 8 | First `deploy-rpi3` (full config), post-switch probe, confirm `journal_enabled: false` and no `journal.db` on the Pi | High | M | Feature |
| 9 | "rpi3 return checklist" (queue row 3517): resolver asymmetry on the Pi, one forced `.53` failover to the Pi and back, `dig` parity on both, then tick the rpi3 rows in `TODO_LIST.md` and the libraries in one tool call | High | M | Quality |
| 10 | Docs: `docs/services/rpi3-dns.md` (role, bring-up, clock, journal, old-card history, evidence path), AGENTS.md routing row and app count, FEATURES.md rows, CHANGELOG entry | High | S | Documentation |
| 11 | Annotate the two sources whose claims failed: FEATURES.md "not provisioned" and the 2026-11-07 reports' "rpi3 live at 23:28" | Medium | S | Documentation |
| 12 | Harvest this report's §f into `TODO_LIST.md` and the domain libraries under the intake control (at most three new rows) | Medium | S | Documentation |
| 13 | Evidence hygiene: replace or delete the absolute-symlink copies in `~/.cache/systemnix-forensics/rpi3-card-2026-12-03/etc/`, add a README | Medium | S | Cleanup |
| 14 | Decide on tracking on the SD card: with the journal off, `tracking.db` (SQLite, METADATA_ONLY) still writes on every query; either an option that turns tracking off for flash hosts or an explicit owner "keep" | Medium | S | Decision |
| 15 | Selftest for `rpi3-flash.sh` (fixture by-id tree with a DAS disk, an SSD, a mounted card, a swapped card, two cards, a too-small card) wired as a check | Medium | M | Quality |
| 16 | Keep eth0 stability on record after first boot: count `smsc95xx` register/unregister and `Link is Down` in the first 24 h; if the USB re-enumeration returns, it is power supply or cable, not software | High | S | Bug |
| 17 | If the SD hang returns: replace the SC32G card (kernel quirk `0x00004000`, hung tasks in `__mmc_claim_host`) before touching the image | Medium | S | Bug |
| 18 | Find the source of "Failed to start Apply Kernel Variables" (`net.ipv4.conf.eth0.proxy_arp`, `net.ipv6.conf.eth0.use_tempaddr` applied while eth0 is not up) and order it after the device | Medium | S | Bug |
| 19 | Confirm dnsblockd's DoT forwarders recover once the clock jumps on first boot (cert validity against a firmware-date clock) | Medium | S | Bug |
| 20 | zram swap on the Pi (none configured today) given a 1 GB box running dnsblockd | Medium | S | Feature |
| 21 | Existing row: "Per-host §11 vendorHash gate (rpi3-dns + darwin parity)" | Medium | M | Feature |
| 22 | Existing row: "Make rpi3-dns.home.lan resolve to the rpi3" | Low | S | Bug |
| 23 | Existing rows: "rpi3-dns external emergency-mode alarm" (1-min probe of evo-x2 :22/:443, 3-strike alert) and "Gateway-degraded posture signal" | High | M | Feature |
| 24 | Existing rows: "Second VPN nameserver 192.168.1.151" and "rpi3 netbird enrollment" (owner mints a setup key) | Medium | M | Feature |
| 25 | Existing rows: "rpi3-dns resolv.conf-drift watch" (decision), "Confirm rpi3-dns carries the same buildcatrust CA duplicate", "rpi3-dns failover parity: device registry coverage" | Low | S | Quality |
| 26 | Gatus check for `192.168.1.151` from evo-x2 so the next death pages instead of being discovered by a safety gate | Medium | S | Feature |
| 27 | Move the rpi3 parity legs out of the red-by-design render fixture into an rpi3-only green check (sibling of queue row 485) | Medium | S | Quality |
| 28 | Write the two lessons into `docs/agents/` (absolute symlinks in a foreign root; hand-written protocol probes need a control) | Low | S | Documentation |
| 29 | Decide whether crush, the home-manager tree and the daily provider-update timer stay on the Pi (question 3) | Medium | S | Decision |
| 30 | `allowlistBackup` is off on pool-less hosts: manual unblocks made on the Pi are lost at redeploy; document or accept | Low | S | Documentation |
| 31 | ROADMAP: evo-x2 as LAN NTP server so the Pi syncs time without WAN | Low | S | Feature |
| 32 | ROADMAP: VM test for the bootstrap image contract (no secret needed at first activation) | Low | L | Quality |

## g) Questions I cannot answer myself

1. **Is this SC32G card the one that sat in the Pi on 2026-11-07, and which power supply feeds the Pi?** The card's journal shows the Ethernet chip dropping off the USB bus in every boot and an SD hang at the end; both point at power or card quality, which no command from here can see. What I tried: read the card's journal, the ext4 superblock and `e2fsck -fn` (clean, 4.6 GB lifetime writes). If you have a second card and the official 2.5 A supply, say which to flash.
2. **May I commit, or does the auto-commit daemon own my files?** The harness forbids commits without your explicit word, so the six files sit in a worktree and this report is untracked. On your "commit" I land them as one pathspec commit with a proper message.
3. **Does the Pi stay a crush host?** `systems/rpi3-dns.nix` says "DNS failover + sops only" and installs crush, a home-manager tree for root and a daily provider-update timer on a 1 GB box. Keep, or strip to DNS + sops (smaller image, less to wear and to update)?
