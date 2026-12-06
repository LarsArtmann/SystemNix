# rpi3-dns: deployed on its own config, desktop stage 1 live, t/tree, crush guard landed; open: niri renderer fallback, Pi resets, gateway ruling (status and self-review, 2026-12-06 07:50)

Session part 6 on `rpi3-dns` (Raspberry Pi 3 DNS failover node), owner mode "get this all done", manager dispatching subagents (zai only). Previous record: `docs/status/2026-12-04_21-18_rpi3-dns-sops-consumer-guards-proven-evo-x2-parity-pi-decrypts-both-files-deploy-1-in-flight-niri-desktop-mapped-only-status-self-review.md`. Time span of this part: 2026-12-04 23:00 to 2026-12-06 07:50 (long idle gaps between turns; every timestamp below is from a log or a command, not from memory).

---

## a) Fully done

| # | Item | Evidence |
| --- | --- | --- |
| 1 | Deploy 1 triaged and fixed | Died 21:19 rc=255: `nixos-rebuild --build-host localhost` ssh-es to `lars@localhost`, which is not key-authorized on evo-x2 (`ssh -o BatchMode=yes localhost true` rc=255, live). `--build-host localhost` removed from `scripts/rpi3-deploy.sh`; local build is the default. |
| 2 | Pi runs its own configuration | Deploy 3 (`deploy-3.log`): 80 paths copied, switch completed. Pi: `nixos-rebuild list-generations` shows generation 2 built 2026-12-05 03:48, `readlink /run/current-system` = `zm0c516c…-nixos-system-rpi3-dns-sd-card-27.05.20261201.c555305`, `systemctl is-system-running` = running, 0 failed units. |
| 3 | DNS failover node works on the Pi | dnsblockd `active`, 23 blocklists, 2,160,110 domains loaded (`journalctl -u dnsblockd`), `MemoryCurrent` 445,599,744 of `MemoryMax` 805,306,368. `dig home.lan @127.0.0.1` = 192.168.1.150, `dig example.com @127.0.0.1` answers (104.20.23.154, 172.66.147.243). keepalived `active`, `(VI_DNS) Entering BACKUP STATE` (evo-x2 is MASTER on `.53`). `/etc/resolv.conf`: `127.0.0.1`, `9.9.9.9`. |
| 4 | Secrets on the Pi | `/run/secrets`: `dnsblockd_ca_cert` (1894 B), `dnsblockd_ca_key` (3271 B, 0400), `vrrp_auth_password` (20 B). Exactly the three declared. |
| 5 | sops consumer guards, `.sops.yaml` first rule, two re-encrypted files: PORTED TO MASTER | Daemon commit `52b52364e` (2026-12-05 09:25, 7 files). |
| 6 | Parity of evo-x2 after the port, proven on master | Snapshot harness on master: evo-x2 normalised definition `cmp`-identical to the worktree's after snapshot; Pi = 3 secrets, 1 template (`dns-failover-env`), 0 failing assertions. (`/home/lars/.cache/rpi3/parity-master.json`) |
| 7 | `scripts/sops-value-types.sh` | rpi3-dns: 3 declared keyed secrets in 2 files, 0 not a string; evo-x2: 88 in 39 files, 0 not a string. Both rc=0. |
| 8 | New fixture leg proven | The `rpi3.sops.secrets` leg in `tests/test-dns-blocker-render.nix` ran green inside `checks.x86_64-linux.dns-blocker-render` (`fixture-2.log`, rc=0). Caveat in c) below: the check is red on master for an unrelated reason. |
| 9 | Crush guard narrowed | `crush.yaml` block in `sops.nix` now guarded by `svcEnabled "crush-daily"` (was `builtins.hasAttr primaryUser config.users.users`). Subagent proof: evo-x2 snapshot `cmp`-identical and still declares `zai_api_key`, `gemini_api_key`, `minimax_api_key`; Pi with a `lars` user added still declares exactly its 3 secrets. Daemon commit `08cddc897`. No AI keys on the Pi. |
| 10 | Desktop stage 1 implemented and deployed | `platforms/nixos/rpi3/desktop.nix` (192 lines + greetd anchor), imported from `default.nix`. greetd without greeter, autologin `lars` into `dbus-run-session niri-session`; niri 26.04 from nixpkgs; foot; bash with the common aliases; PipeWire + WirePlumber (ALSA only); gtk portal with after-niri drop-ins; polkit-gnome; DejaVu fonts only. aarch64 build fetched 270 paths from cache, compiled nothing (`desktop-build-1.log` rc=0). Deploys 4 (`deploy-4.log`, rc=0) and 5 (`deploy-5.log`, rc=0). Live: `niri.service` (user lars) active 2.5 h without restart, RSS 14,476 kB; `HDMI-A-1` connected, enabled, dpms On, fb 1920x1080. |
| 11 | `t` and `tree` on the Pi | `pkgs.tree` + `programs.bash.shellAliases.t = "tree -h -L 2 -C --dirsfirst"` (same shortcut as evo-x2's `platforms/common/programs/shell-aliases.nix`; for `lars` via the common aliases in foot's bash). Live: `t is aliased to ...`, `/run/current-system/sw/bin/tree` present. `btop` 1.4.8 present. |
| 12 | greetd start loop fixed | greetd is `wantedBy = [ "graphical.target" ]` (nixpkgs `greetd.nix:167`) and this host never reaches graphical.target, so after deploy 4 nothing started. Fix: `systemd.services.greetd.wantedBy = [ "multi-user.target" ]`. Before the fix greetd had `restart counter is at 622` in the Pi's journal (pre-fix loop during the gen 3 window). |
| 13 | Docs written (daemon-committed) | `docs/services/rpi3-dns.md` (runbook, 202 lines, deploy-1 outcome and command corrected by me); `docs/DOMAIN_LANGUAGE.md` (+5 rows: rpi3-dns, DNS failover peer, keepalived, Gateway asymmetry, SD card discipline); `docs/agents/secrets.md` (+22 lines "Consumer guards and new hosts"); `docs/agents/nix-flakes.md` (+3 lessons: `?` literal name, alejandra chain re-indent, `--build-host localhost`). |

## b) Partially done

1. **Desktop stage 1: running, not proven to render.** niri logs `failed to initialize renderer, falling back to primary gpu: software EGL renderers are skipped` and `no allocator available for device` (Mesa vc4 has no GLES 3; ZINK fails: `Couldn't get V3D IDENT0`). The compositor is alive and holds the Wayland socket, but nobody has looked at the monitor. No `foot` process exists although the config says `spawn-at-startup "foot"`. I cannot see the screen; the owner has to look (question 1).
2. **Desktop user**: `lars` exists (uid 1000, wheel/video/audio, SSH keys same as root), but `hashedPassword = "!"`: `sudo` and polkit prompts cannot authenticate.
3. **`dns-blocker-render` check**: the new Pi leg is green, the whole check is red on master. Root cause found by the fixture subagent: evo-x2's host config is gutted since 2026-11-07 (`platforms/nixos/system/dns-blocker-config.nix:267`, `# atewayEnabled = ;`, commits `8001259f0` 21:57 and `4bccc4646` 22:00, decrypt lists emptied). The live evo-x2 dnsblockd config (`/nix/store/jk3kfb4y…-dnsblockd-config.yaml`) carries zero `gateway_*` keys, so live = OFF for four weeks. The subagent restored the armed lines (check went green, `fixture-2.log` rc=0); I UNDID that restore in the worktree because a 2026-11-08 report already calls the edit "owner-side, re-arming needs a ruling". Ruling open (question 2).
4. **Runbook** covers the DNS node; the desktop, the greetd anchor and `t`/`tree` are not in it yet (its "Planned: niri desktop" section is now stale).
5. **Return checklist (queue row 3517)**: dig parity on the Pi done (item a3); asymmetry pin exists only as the fixture leg; the `.53` failover drill (force the address to the Pi and back) NOT run.

## c) Not started

- AGENTS.md, FEATURES.md, ROADMAP.md, CHANGELOG.md entries; TODO harvest (at most 3 new rows); annotation of the stale claims named in the 21-18 report (16 vs 17 secrets, "12 of 12 samples continuous undervoltage", "hardware not provisioned", subagent model line).
- SD image fix: `systemd.services.expand-root-partition.serviceConfig.ExecStart` override + negative test + upstream filing.
- Undervoltage follow-ups (`vcgencmd get_throttled`, kernel 6.18.65 `raspberrypi-hwmon.c` revision).
- statix / deadnix on the edited files.
- DMS (stage 2) and the trimmed Pi niri config beyond stage 1 (stage 3 is partially inside stage 1: blur and animations off, HDMI-A-1, foot bind).
- Worktree cleanup: `~/.cache/rpi3/wt`, `wt2`, `wt2-snap` still registered; `bootstrap` GC root still needed.
- Final evidence README under `~/.cache/systemnix-forensics/rpi3-card-2026-12-03/`.

## d) Totally fucked up (or close)

1. **The Pi reset at least four times without a known cause.** Boot ids: `b27401a6…` (owner power-cycle 20:05) ended 23:00:02; `0023a66a…` ended 23:40:49; `ff7904f3…` from 23:40:49; deploy 2's closure copy broke at 23:44:45 (`error: write of 4096 bytes: Broken pipe`) while the Pi came up as `441f9624…` (uptime 8 h at 09:23); `f461d3b4…` booted 2026-12-05 13:25 (uptime 49,656 s at 05:07). No OOM lines (grep count 0 over the journal), journald reports "uncleanly shut down". Two of the resets line up with closure imports (heavy SD write + LAN), the others do not. This is the power problem the owner flagged; it is NOT fixed and I only logged it. The SD card is written to after each unclean shutdown (journal.db 17.9 GB on evo-x2 is not the Pi's problem, but the Pi's own journal is truncated: `system@000661d7….journal~ is truncated, ignoring file` on every read).
2. **I let a subagent change evo-x2's host config.** The fixture-fix prompt said "fix at the root" and did not forbid the evo-x2 host file; the subagent restored the gateway lines. I caught it by verifying its claim against master and the live config, and undid it before anything shipped. No damage reached evo-x2 (it is not deployed from this work), but the prompt was too loose.
3. **Deploy 1 wasted six minutes** on a build-host flag that was never tested; the 19-25 report had already noted the deploy script was never run live.
4. **Session idle gaps**: between my turns hours passed (deploy 3 "ended 00:12 rc=255" while the activation itself completed; I read the result at 09:23). I did not watch background jobs to completion; the owner had to tell me twice ("check the output", "jobs need watching").
5. **The Pi's journal is nearly useless for forensics**: truncated file ignored on every read, clock without RTC jumps at boot (journal timestamps of early boot land on Nov 5). Reset forensics need another source (`pstore`, a serial console, or the evo-x2 side of the ssh session).
6. **greetd looped 622 times** on the Pi during the window between deploy 4 and deploy 5 (it was `enabled` but not started by the switch; the counter comes from the gen 3 window where the session could not render). Cost: CPU and SD writes on a box whose first job is DNS.

## e) What we should improve

1. **Power before desktop.** Until the resets stop, the failover node is not trustworthy. Measure: a proper PSU and cable (the `Undervoltage detected!` line appears every boot, T+30 s), then a soak with a closure copy as the stress test.
2. **Persist evidence across Pi resets**: enable pstore/ramoops if the vendor kernel has it, or log to evo-x2 over the network (`journalctl -m` / systemd-journal-remote), so the next reset has a cause.
3. **Renderer decision for niri on vc4**: either accept the fallback path (if the owner sees a desktop), or switch the Pi to a GLES 2.1 capable compositor (cage + a kiosk app, or labwc/sway which render on GLES 2) and keep niri for x86. Decide after question 1.
4. **Display manager anchor belongs in a check**: a fixture leg `rpi3.systemd.services.greetd.wantedBy` contains `multi-user.target`, so the 622-restart class cannot return.
5. **Subagent prompts for shared modules must name the forbidden files explicitly** (lesson from d2): "never edit anything under `platforms/nixos/system/` or `platforms/common/`" plus "report, do not fix, if the failure is outside your scope".
6. **Watch background jobs**: `job_output --wait` immediately after dispatching a deploy; do not end the turn with a job running.
7. **Run the deploy script, not a hand-typed nixos-rebuild line**, so the post-switch probe (units, dig, memory) is exercised and its own bugs surface.
8. **The Pi's journal**: `Storage=volatile` plus remote forwarding to evo-x2 would remove SD writes and the truncated-file class in one step (SD card discipline).
9. **Queue hygiene**: rows 250, 262, 691, 762, 775 in `TODO_LIST.md` concern rpi3-dns and predate this session; several are now answerable from this report (row 775: `rpi3-dns.home.lan` answers with 192.168.1.150 because the Pi mirrors evo-x2's local zone; row 250: gateway ruling).

## f) Next tasks (ranked)

1. Owner looks at the Pi's monitor: desktop visible? Super+T opens foot? (blocks 2, 3, 4)
2. Owner ruling: re-arm evo-x2's DNS gateway (`dns-blocker-config.nix:267`) or update the fixture to "off". Until then `dns-blocker-render` stays red.
3. Set a password for `lars` on the Pi (owner, on the device) or decide sudo is SSH-root-only.
4. Fix the Pi's power (PSU, cable, undervoltage), then a closure-copy soak test.
5. Network journal forwarding from the Pi to evo-x2 (or pstore) for reset forensics.
6. If niri does not render: evaluate sway/labwc/cage on vc4, or zram bigger; report with a screenshot path.
7. Fixture leg: greetd `wantedBy` includes `multi-user.target`.
8. Fixture leg: desktop module present for rpi3-dns (niri package is aarch64, `programs.niri.enable`).
9. `.53` failover drill: force VRRP to the Pi and back; dig parity from a LAN client (row 3517, row 250's drill part).
10. Update `docs/services/rpi3-dns.md`: desktop section, greetd anchor, `t`/`tree`, crush guard, Pi reset log, deploy 2/3 outcomes.
11. AGENTS.md: host table row for rpi3-dns, routing line, lessons (`--build-host localhost`, greetd/graphical.target, subagent forbidden-files rule), fix the subagent model line (dispatch takes `provider zai`, `model glm-5.3-flash`).
12. FEATURES.md: rpi3-dns row (DONE for DNS failover, PARTIALLY DONE for desktop); ROADMAP.md: DMS on the Pi only if measured footprint fits.
13. CHANGELOG.md entry for the Pi bring-up.
14. TODO harvest (max 3 new rows; tick 3517 partially; answer rows 775, 762, 691 from this report).
15. SD image fix: override `expand-root-partition` ExecStart (strip blanks from the lsblk partition number), negative test, flash-verify on a spare card.
16. File the nixpkgs sd-image issue upstream (verify-before-filing, github-voice).
17. statix + deadnix on `platforms/nixos/rpi3/*`, `sops.nix`, `tests/test-dns-blocker-render.nix`.
18. Undervoltage: `nix shell nixpkgs#libraspberrypi -c vcgencmd get_throttled` on the Pi; read the 6.18.65 `raspberrypi-hwmon.c`.
19. Pi journal: `Storage=volatile` plus forwarding, or accept SD writes and document.
20. zram on the Pi is 442 MiB (50 %) and 123 MiB in use with the desktop idle: re-measure after foot and a browser-less session; raise `memoryPercent` only if dnsblockd's 768M cap stays safe.
21. `foot` not spawned at startup: find why (journal of uid 1000 shows nothing from foot); test `Mod+T`.
22. niri `Mod+Shift+E` restarts after 30 s: decide whether that is the wanted logout on a single-user box.
23. xwayland-satellite is missing (`error spawning xwayland-satellite`): add it or document no X11 apps.
24. `services.gnome.gnome-keyring.enable = lib.mkForce false` and the gnome portal drop-in reference a portal that is not installed: remove the dead drop-in.
25. Remove the three worktrees (`~/.cache/rpi3/wt`, `wt2`, `wt2-snap`) and decide BuildFlow's `.github/dependabot.yml` edit in `wt`.
26. Evidence README under `~/.cache/systemnix-forensics/rpi3-card-2026-12-03/`.
27. Keep `~/.cache/rpi3/bootstrap` GC root until the Pi has survived one reboot on its own generation (it has: boot f461d3b4 booted gen 3), then drop it.
28. Bootstrap generation 1 on the Pi still has the broken `expand-root-partition`; a reboot into it via bootloader menu would be harmless (root is grown), document it.
29. Annotate stale claims: 19-25 report (16 vs 17 secrets; "12 of 12 samples"), 11-53 report (card owner, display overlay), FEATURES "hardware not provisioned".
30. Record the `dns-blocker-config.nix` gutting in `docs/todo/services.md` as a `[decision]` row if none exists with the 2026-12-05 evidence (live config has no gateway keys).
31. `scripts/rpi3-deploy.sh` post-switch probe never ran live: run the script for the next deploy.
32. CI: `Go deps audit` run 47516916218 red; not inspected (AGENTS.md says last green 2026-10-31; not caused by this work, but unverified).
33. `crush-update-providers` timer on the Pi serves nothing (no keys, no crush use): remove with the crush package, or keep and document.
34. `docs/DOMAIN_LANGUAGE.md`: DNS table column width now misaligned by 2 to 3 chars (cosmetic).
35. `programs.bash.shellAliases.t` duplicated for root and `lars`: single-source it once the Pi gets home-manager for root (or leave, documented).
36. Re-verify after the next evo-x2 deploy that the evo-x2 sops set still matches `parity-evo-x2.after.json` (the crush guard changed after that baseline; the crush-guard subagent proved parity once, on the worktree).
37. Pi kernel: `bcm2835_*` staging modules and Bluetooth `tx timeout` spam at boot: blacklist unused modules (bluetooth, v4l2 codec) to save RAM.
38. `hardware.enableRedistributableFirmware = lib.mkForce false` on the Pi: confirm no Wi-Fi/BT need later.
39. Add the Pi to Gatus / SigNoz (dnsblockd stats port, keepalived state) once it has survived the power fix.
40. Add `rpi3-dns.home.lan` to the local zone with its own address (row 775) once the owner confirms the wildcard answer is not wanted.
41. `tests/test-dns-blocker-render.nix` header comment says "journal WAL pinned on here" for evo-x2: true; add the rpi3-dns desktop assertion list (items 7, 8).
42. `platforms/nixos/rpi3/desktop.nix`: the comment "Nautilus is the gnome portal's file chooser" while only the gtk portal is installed: clean the comment.
43. Write the "subagent prompt rules" lesson into the project's AGENTS.md (forbidden files, report-don't-fix outside scope).
44. Soak: leave the desktop idle for 24 h and read `MemoryCurrent` of dnsblockd, zram use, and the boot id (reset detection).
45. Check the Pi's SD card health (`mmcblk0` lifetime writes in sysfs if exposed).
46. The Pi's `/etc/resolv.conf` second nameserver `9.9.9.9`: confirm it is intended (fallback past dnsblockd on a box that IS the resolver).
47. `silent-sddm`/greetd choice is now settled (greetd); close the related note in the 21-18 appendix.
48. `home-manager-lars.service` on the Pi pulls `git` for lars only: fine; note in runbook.
49. Decide whether `lars` on the Pi should have fish (owner preference on evo-x2) once RAM allows.
50. Final status report for the whole rpi3-dns bring-up once items 1 to 9 are closed.

## g) Questions (cannot be figured out by me)

1. **Is there a niri desktop on the Pi's monitor right now, and does Super+T open a terminal?** I can prove the compositor process, the Wayland socket and the HDMI state, not a picture; the renderer fell back and no `foot` process exists.
2. **evo-x2's DNS gateway: re-arm or keep off?** Master and live have been OFF since 2026-11-07 22:00 (`# atewayEnabled = ;`, decrypt lists empty, zero `gateway_*` keys in the running config). The fixture demands ON. Say "re-arm" (I restore the three lines from blob `dbcc3c40c` and the check goes green) or "keep off" (I rewrite the ten fixture legs to pin OFF).
3. **Power on the Pi: which PSU and cable are connected, and may I use the closure copy as a stress test while you watch the board?** Four resets without a cause; I cannot see the hardware.

## Evidence paths

`/home/lars/.cache/rpi3/`: `deploy-1..5.log` (+ `deploy-1.status`, `fixture-1.status`), `fixture-1.log` (red, 10 gateway legs), `fixture-2.log` (green with the gateway restore), `parity-master.json` / `parity-master.err`, `parity-evo-x2.after.json`, `parity-crushguard.json`, `cg-base.json` / `cg-new.json`, `pi-lars-probe.nix`, `desktop-build-1.log`, `svt-rpi3.log`, `svt-evo.log`, and the Pi probe scripts `post-deploy-1.sh`, `desktop-probe.sh`, `greetd-probe.sh`, `niri-probe.sh`, `fb-probe.sh`, `journal-probe.sh`, `prevboot-probe.sh`. Worktrees: `~/.cache/rpi3/wt` (HEAD `42a7e8165`, all its edits now on master), `wt2` (HEAD `2580f197a`, edits on master), `wt2-snap` (git-less copy used for one build).

## Self-review

- Every number above was read from a command output in this session; none is recalled from an earlier report without saying so.
- "Deploy 3 rc=255" is the ssh exit status of the activation step; the activation itself completed (generation 2 current, `is-system-running` = running). I did not find out why ssh returned 255 there; the Pi's boot id did not change across that deploy (ff7904f3 before, 441f9624 after: it DID change, so the Pi reset once more between 00:12 and 09:23; counted in d1 as the fourth reset).
- Not verified: that the `.53` address moves correctly (drill not run); that dnsblockd on the Pi answers with the same block/allow decisions as evo-x2 (only two dig probes); niri's picture; the `Go deps audit` failure.
