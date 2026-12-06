# rpi3-dns: DNS failover node runbook

**Host config:** `systems/rpi3-dns.nix` + `platforms/nixos/rpi3/default.nix` (kernel, dns-blocker, dns-failover, sops, desktop stage 1)
**Scripts:** `scripts/rpi3-flash.sh` (SD card writer, app `nix run .#rpi3-flash`), `scripts/rpi3-deploy.sh` (deploy over SSH, app `nix run .#deploy-rpi3`)
**Created:** 2026-12-04, from the five `docs/status/2026-12-04_*rpi3-dns*` reports; the 2026-12-06 07-50 report (`docs/status/2026-12-06_07-50_rpi3-dns-deployed-desktop-stage1-live-t-tree-crush-guard-niri-renderer-fallback-pi-resets-gateway-ruling-open-status-self-review.md`) is the latest word wherever they disagree

**STATE at writing (2026-12-04 21:18):** the Pi ran the bootstrap toplevel (`rjmh5gvr…-nixos-system-rpi3-dns-sd-card-27.05.20261201.c555305`); deploy 1 (2026-12-04 21:13) died at 21:19 rc=255 before building anything: `nixos-rebuild --build-host localhost` ssh-es to `lars@localhost`, which is not key-authorized on evo-x2; the build host flag was dropped from `scripts/rpi3-deploy.sh` so the closure builds locally. The sops consumer guards, the `.sops.yaml` Pi rule and the re-encrypted secret files existed only in the worktree `/home/lars/.cache/rpi3/wt`, not on master.

**STATE at 2026-12-06 07:50 (from the 07-50 report):** generation 4 is live (deploy 5, `261997f4e`: the greetd anchor and
the wrapper fix); the current boot is `f461d3b4…`, up since 2026-12-05 13:25. dnsblockd is active: 23 blocklists,
2,160,110 domains loaded, `MemoryCurrent` 445,599,744 B against the `MemoryMax` 805,306,368 B (`768M`) cap. keepalived is
BACKUP (evo-x2 is MASTER on `.53`). zram is 442 MiB (50 %, lz4), 123 MiB in use with the desktop idle. Desktop stage 1 is
up (`niri.service` for `lars`, RSS 14,476 kB, no restarts; `HDMI-A-1` connected, enabled, dpms On, fb 1920x1080), but the
picture on the monitor is unverified and the Pi has reset at least four times without a known cause (defect below; power
supply suspected, owner question open).

## Role

The VRRP failover peer for evo-x2's dnsblockd. Both hosts run the same `dns-blocker` module on :53; clients point at the
virtual IP 192.168.1.53/24 (`networking.local.virtualIP`), which keepalived moves between them. On the Pi: priority 50
(VRRP state BACKUP, `noPreempt`, the module maps priority < 100 to BACKUP), router ID 53, the auth password from the sops
template `dns-failover-env` (`VRRP_AUTH_PASSWORD`, root:root 0400), and the health script `chk_dns` (`host google.com
127.0.0.1` every 5 s, fall 3, rise 2; a failing probe releases the virtual IP).

It is deliberately NOT a second evo-x2. The asymmetry is pinned by the render test since 2026-10-28 (see `docs/services/dnsblockd.md`):

- No gateway/DNS lie: `gatewayEnabled` stays false, the filter proxy stays off. A filtered name during failover is a
  connection failure, not a block page.
- No dnsblockd journal (`journal.enable = false`): no WAL on the SD card.
- `dnsRateLimitPerSec = 0` (unlimited): a failover never throttles every client during an evo-x2 outage.
- Different block IP: blocked names answer with 192.168.1.151 (the Pi's own address) instead of evo-x2's .200, so a
  client can tell which resolver answered.
- Block page on that address: `dnsBlockResponse = "zero_ip"` is upstream's name for the ADDRESS answer (never
  0.0.0.0), so a browser that asked for a blocked name lands on `192.168.1.151:80`, or `:443` for HTTPS (certificate
  signed by the dnsblockd CA). That listener serves the block page and its visitor forms only, where a visitor can
  allow the name for their own device; the dashboard and admin API are on the loopback stats listener
  (`127.0.0.1:9090`), and the operator panel is `dnsblock.home.lan` on evo-x2. Read the listener's status codes with
  care: it answers 200 with the block-page HTML for every path, `/dashboard` included (verified on the host
  2026-12-05).
- Local zones mirror evo-x2 (home.lan wildcard and records, the cloud alias zone as records plus forwarding), DoT
  forwarders 1.1.1.1 and 9.9.9.9 on :853, DNSSEC on, IPv6 answering off.

RAM priority when DNS and a desktop do not fit: DNS first, then desktop (the working proposal of the 21-18 report; the
owner question was still open).

## Hardware and first-boot facts

- Raspberry Pi 3 Model B Rev 1.2 (`a02082`), aarch64-linux, Ethernet 192.168.1.151/24 (`networking.local.piIP`),
  100 Mbps full duplex, MAC `b8:27:eb:4e:4f:53`.
- Vendor kernel 6.18.65 from nixos-hardware's Raspberry Pi kernel expression, cross-compiled from x86_64 (75 min under
  load, 2026-12-04; it can only be built on an x86_64 Linux host, which is why the config pins a cross pkgs set).
  Booted nixos-version at bring-up: `27.05.20261201.c555305` (NixOS unstable).
- Root filesystem 30 G (after the manual grow below; 2.0 G used at 21:18). About 886 MiB usable RAM
  (`MemTotal 906856 kB`; 885 MiB total, 486 MiB free at 21:18). zram swap 50 %, lz4.
- Root SSH by key only (`PermitRootLogin prohibit-password`, `PasswordAuthentication no`; keys: lars and lars-evo-x2).
  No `lars` account at bring-up (one exists since desktop stage 1, 2026-12-05: uid 1000, wheel/video/audio, SSH keys
  same as root, see niri desktop below). `btop`, `dig`, `glow`, `tree` and crush in `environment.systemPackages` (`glow` is
  declared, issue #150; before that it existed only as an imperative add to root's profile, 2026-12-05). Firewall:
  22/tcp, 53/tcp+udp (keepalived adds `openFirewall`) and 80/443 tcp, which the dns-blocker module opens for its
  block-page listener (issue #148: until 2026-12-06 the Pi bound `.151:80/443` and dropped both).
  systemd-timesyncd against 162.159.200.1, 162.159.200.123, 216.239.35.0,
  synchronized in the first boot.
- `t` and `tree` (live 2026-12-06): `pkgs.tree` for the command and the evo-x2 shortcut
  `t = "tree -h -L 2 -C --dirsfirst"` for root and `lars` alike. Root gets it from `programs.bash.shellAliases` in
  `default.nix` (root has no home-manager), `lars` from the same common-aliases module (with `kop` removed, its
  keepassxc is not installed); aliases land in `/etc/bashrc`. Verified live: `t is aliased to ...` and
  `/run/current-system/sw/bin/tree` present.
- Host key fingerprints (verify at first contact; `~/.ssh/known_hosts` on evo-x2 is a regular file, not home-manager
  managed): ED25519 `SHA256:TBpNBHIamwSdXbU34PgCCNRtc4NJEjUTXBBXFBTjm7M`, RSA
  `SHA256:lNVYhg8tBraI0QmYEun3rfPW4x7GCzM20jFmG8be1cs`, MLDSA `SHA256:bWmk/Zuj94ZS6skkbW27md9dkdZLMauQK6J5HbVWbN4`.

## Known defects

### greetd autologin: the session wrapper must not use `dbus-run-session` (fixed 2026-12-06)

The first stage-1 wrapper (generation 3, live 2026-12-05 19:20) ran `dbus-run-session -- niri-session`. `niri-session`
imports its whole environment into the user manager (`systemctl --user import-environment`, no list), so the address of
that private bus (`unix:path=/tmp/dbus-…`) landed in the `lars` manager's environment block and outlived the session.
Every later start of that user's dbus-broker inherited the dead address and exited at once (`dbus-broker-launch … ERROR
launcher_connect … No such file or directory`), so the `lars` user bus could not come up while the manager lived. Two
effects, both live from 19:20 until the fix:

- `nix run .#deploy-rpi3` ended with `Error: Failed to subscribe to systemd dbus messages` for `lars`, `warning: user
  activation for lars failed`, exit 4 (two runs: 19:35 and 20:41). The system part of each switch had completed.
- The session's own `systemctl --user start niri.service` could not start the compositor, so greetd restarted every
  32 s: 622 restarts by 02:15.

Fix `261997f4e`: the wrapper runs `niri-session` directly (the greetd session already carries the real bus address)
and copies the session's stderr into the journal (`exec 2> >(tee /dev/stderr | systemd-cat --identifier=niri-session)`).
Live repair when it recurs: `systemctl stop greetd.service` ends the loop, the `lars` manager exits with the session and
the block is gone; the next switch starts greetd again. Proof: switch at 02:39:32 from a stopped greetd, then 02:49:26
with `lars` logged in (`reloading user units for lars...`), both rc 0; greetd `NRestarts=0` since.

### expand-root-partition fails: grow the root partition by hand

The SD image's `systemd.services.expand-root-partition` computes the partition number with `lsblk -npo MAJ:MIN | awk -F: '{print $2}'`.
util-linux 2.42.4 pads that single column to the header width, so the value arrives as `179:2  ` (two trailing blanks)
and `sfdisk` answers `failed to parse partition number`. Every fresh card boots with a 2.4 GB root. Diagnosed with its
mechanism in the 2026-12-04 19-25 status report §a 4. The fix is in tree since 2026-12-06: `platforms/nixos/rpi3/default.nix`
overrides the unit's `ExecStart` with the upstream script plus `tr -d '[:space:]'` (negative test group `sdimage`). It is NOT
yet proven on a fresh card: the next image or deploy plus a reboot on an ungrown card is the proof. Until then, grow by
hand after the first boot (live 2026-12-04 16:02, run ON the Pi; it asserts partNum 2 and the
expected geometry first):

```bash
# read start sector and disk size first, then:
echo "<start>,+,83,*" | sfdisk -N 2 --no-reread /dev/mmcblk0
partprobe /dev/mmcblk0
resize2fs /dev/mmcblk0p2
```

This card: start sector 77824, 62,333,952 disk sectors, partition 2 grown to 62,256,128 sectors, filesystem to
7,782,016 4k blocks. The scratch script is `~/.cache/rpi3/grow-root.sh` on evo-x2, not promoted to `scripts/`.

### The undervoltage flag is a sticky bit, not a voltmeter

Every boot so far prints exactly one kernel line (`hwmon hwmon1: Undervoltage detected!`, T+22 s and T+30.9 s observed)
and zero `Voltage normalised` lines. The sysfs flag `/sys/class/hwmon/hwmon1/in0_lcrit_alarm` (driver `rpi_volt`,
raspberrypi-hwmon) reads 1 at every sample, 12 of 12 in one window: the driver latches the firmware's sticky
undervoltage bit (bit 16 of `RPI_FIRMWARE_GET_THROTTLED`, polled every 2 s), so the flag is a "has occurred" bit, not a
voltmeter. Judge the power state by counting kernel lines: one `detected` and zero `normalised` per boot means the
detector latched in every window since boot. Unverified: whether the 6.18.65 kernel carries this driver revision
(provenance was read from torvalds master only). There is no `vcgencmd` on the Pi;
`nix shell nixpkgs#libraspberrypi -c vcgencmd get_throttled` would read the raw bits (`0x1` now against `0x10000`
since boot) and settle it: proposed, never run. The Pi ran on evo-x2's USB power at bring-up; the owner power cycled it
between 19:29 and 20:05 after a possible power fix and the detector reported the same picture. 51 °C measured at 19:29.

### The Pi resets without a known cause (open, power supply suspected)

Boot ids in order: `b27401a6…` (the owner power-cycled between 19:29 and 20:05 that evening) ended 2026-12-04 23:00:02;
`0023a66a…` ended 23:40:49; `ff7904f3…` from 23:40:49; `441f9624…` (uptime 8 h when read at 2026-12-05 09:23);
`f461d3b4…` from 2026-12-05 13:25, still current at the 07-50 report. At least four resets, cause unknown: no OOM lines
in the journal (grep count 0) and journald reports `uncleanly shut down`. Two of the resets line up with closure
imports (heavy SD write plus LAN traffic), the others do not. The owner flagged the power problem; it is NOT fixed, and
the open owner question is which PSU and cable are connected and whether the closure copy may double as a watched
stress test. Deploy 2 died inside this window (see Deploy). Forensics are handicapped: the Pi's journal is truncated on
every read (`system@000661d7….journal~ is truncated, ignoring file`) and the clock jumps at boot, so the next reset
needs another source (pstore, a serial console, or the evo-x2 side of the ssh session).

### Smaller quirks

- The clock starts at the image epoch (2026-11-05 14:25:21) until the first NTP jump, so `uptime` lies (it showed
  29 days) and the journal holds two clock domains: date-qualify journal reads across the jump. The boot stamp in
  utmp keeps the pre-jump time as well, so `uptime` and `who -b` stay wrong for the whole boot: on the 2026-12-05
  15:18 boot `uptime` read 63 minutes high all day (`up 15:24` against `/proc/uptime` 14:21:33 at 05:39:38 the next
  morning, `who -b` saying 14:14). Read `/proc/uptime` for the real uptime.
- No PSI on the Pi kernel (`/proc/pressure/*` absent in the bootstrap image). The mini-UART console driver fails to
  probe (`-EINVAL`); whether `ttyAMA0` works is untested. HDMI shows the text console.
- The bootstrap image's resolv.conf names 127.0.0.1 first while nothing listens on 53 yet (each lookup fails once, then
  falls back to 9.9.9.9).
- Uninvestigated: something wrote 25 MB to `/` in 48 min on the fresh card; the journal is only 8 MB, so it is not the
  journal.

## Secrets

- The Pi is a recipient of exactly two sops files: `platforms/nixos/secrets/dns-failover.yaml` and
  `platforms/nixos/secrets/dnsblockd-certs.yaml`. The first rule in `.sops.yaml` grants exactly those two (to evo-x2 and
  the Pi) and must stay first, the first matching rule wins. The Pi declares exactly three secrets plus one template:
  `dnsblockd_ca_cert` (0444, public material), `dnsblockd_ca_key` (0400), `vrrp_auth_password`, `dns-failover-env`; a
  fixture leg in `tests/test-dns-blocker-render.nix` pins that exact set.
- The Pi holds the dnsblockd CA PRIVATE key on purpose: the failover peer terminates TLS for the block page while
  evo-x2 is down (owner decision, 2026-12-04). Reverting the recipient is one `updatekeys`; a real revocation needs a
  CA rotation, because git history keeps the version that carries this recipient.
- Every secrets file block in `modules/nixos/services/sops.nix` is wrapped in `lib.optionalAttrs (svcEnabled "<service>")`,
  so a host without the consumer neither declares the secret nor decrypts the file. New blocks must carry the guard of
  their consumer.
- The `crush.yaml` block (the three AI provider keys) is guarded by the `crush-daily` service being enabled
  (`lib.optionalAttrs (svcEnabled "crush-daily")`), NOT by a primary user existing (narrowed 2026-12-05, daemon commit
  `08cddc897`, it was `builtins.hasAttr primaryUser config.users.users`). That matters now that the Pi HAS a `lars`
  user for its desktop: it still declares exactly its three secrets plus the `dns-failover-env` template and no AI keys
  (proven by snapshot parity, `parity-crushguard.json`).
- The Pi's sops age identity is derived from `/etc/ssh/ssh_host_ed25519_key` via `ssh-to-age`; the public key
  `age1avvpvy5kky6vu40sp4rq268k3st7mselxzkmyr43848med2l9u9s432k3q` sits in `.sops.yaml` as `&rpi3-dns`, with a comment
  on the rederive: a new installation mints a new host key, so re-derive the anchor, replace it, and run
  `sops updatekeys` on the two files.
- Rules: never put a secret value on a command line. Re-encrypt from an unprivileged shell with the identity in
  `SOPS_AGE_KEY` in RAM only, never sops behind sudo (the sudo journal recorded the identity seven times before the
  rule; see `docs/agents/secrets.md`). Prove a re-encryption by md5 over the `ENC[…]` blobs plus MAC equality, never
  diff a whole secret file into a transcript.

## Operating procedures

### Flash a new card

```bash
nix run .#rpi3-image            # full image; its VRRP secret decrypts only once
                                # the Pi's host key is a sops recipient
nix run .#rpi3-bootstrap-image  # first-boot image: sops OFF, no secret needed
                                # before the host key is registered
nix run .#rpi3-flash -- <image> [device-by-id] [--yes] [--dry-run]
```

`rpi3-flash` refuses anything that is not an SD card (udev `ID_DRIVE_FLASH_SD`), a card with a mounted partition or
active swap, and a card smaller than the image. It zeroes the first and last MiB, writes, reads the bytes back
(O_DIRECT) and compares. It needs root and self-elevates; `--dry-run` needs neither, `--yes` is required without a TTY.
Do not boot a card that fails the read-back.

### Bring up a fresh card

1. Boot the Pi on Ethernet and wait for 192.168.1.151.
2. Verify identity before trust: the ARP entry's MAC, then `ssh-keyscan` + `ssh-keygen -lf` against the three
   fingerprints above; replace a stale `known_hosts` entry with `ssh-keygen -R` first.
3. Grow the root partition by hand (defect above). The card holds nothing unique; a reflash costs about 4 minutes.
4. Derive the age recipient from the Pi's host key, register it in `.sops.yaml`, re-encrypt the two files, then deploy
   the real config.

### Deploy

```bash
nixos-rebuild switch --flake /home/lars/projects/SystemNix#rpi3-dns \
  --target-host root@192.168.1.151 --no-write-lock-file
```

The command every deploy so far has actually run (raw line, on evo-x2). NEVER add `--build-host localhost`:
nixos-rebuild then ssh-es to `lars@localhost`, which is not key-authorized on evo-x2, and the deploy dies rc=255 before
building anything (deploy 1, 2026-12-04 21:19). The flag was removed from `scripts/rpi3-deploy.sh`, local build is the
default. The flake attribute is `rpi3-dns`; `.#pi3` does not exist.

`scripts/rpi3-deploy.sh` (`nix run .#deploy-rpi3 -- [switch|boot|test|build|dry-activate] [flake-url]`) wraps the same
move and adds a post-switch probe: unit states, `MemoryCurrent`, resolv.conf, two `dig` answers and NTP, and finally the
block-page listener (its two ports in `nixos-fw`, and a block page fetched from the listener's own address;
`RPI3_TARGET=user@host` overrides the target). That probe has never run live: all five deploys ran the raw line above,
and the script keeps no log (run the script for the next deploy so its own bugs surface).

Deploy outcomes so far: 1 rc=255 (the build-host flag, nothing built); 2 broke mid store copy (`error: write of 4096
bytes: Broken pipe`, 2026-12-04 23:44:45) because the Pi reset under the closure copy (reset defect above); 3 rc=255,
the ssh exit status of the activation step, while the activation itself completed (generation 2 current,
`is-system-running` = running); 4 and 5 rc=0, deploy 5 carrying the greetd anchor and the wrapper fix (the stage-1
aarch64 build fetched 270 paths from cache and compiled nothing).

Exit code 4 with `warning: user activation for <user> failed` means the system part of the switch completed and only that
user's unit reload failed; `status=4/NOPERMISSION` is systemd's name for the exit code, not a permission problem. First
look: that user's manager environment (`DBUS_SESSION_BUS_ADDRESS` must be `unix:path=/run/user/<uid>/bus`) and
`journalctl -u nixos-rebuild-switch-to-configuration.service` plus the journal window around it on the Pi. The
post-switch probe does not run after a failed switch.

### Verify after a deploy

```bash
nixos-rebuild list-generations
systemctl is-active dnsblockd keepalived sops-install-secrets
journalctl -b -u sops-install-secrets
dig +short home.lan @127.0.0.1
dig +short example.com @127.0.0.1
systemctl show dnsblockd -p MemoryCurrent
journalctl -k | grep -i voltage
systemctl show greetd -p NRestarts --value
journalctl -t niri-session -n 20
iptables -S nixos-fw | grep -E -- '--dport (80|443) '
```

From a LAN client, for the block page:

```bash
dig +short doubleclick.net @192.168.1.151        # 192.168.1.151: the address answer
curl -s -H 'Host: doubleclick.net' http://192.168.1.151/ | grep -o '<title>[^<]*'
```

Reads: `MemoryCurrent` against the 768M `MemoryMax` envelope (GOMEMLIMIT is 576MiB, 75 % of the ceiling); keepalived
reports BACKUP; the voltage grep shows one `detected` and zero `normalised` per boot (see the defect section for what
that means). `btop` is installed for watching the box. greetd's `NRestarts` is 0 unless the session keeps dying (each
restart is one compositor start that failed; 32 s between them while the wrapper defect above was live), and
`journalctl -t niri-session` holds the session wrapper's stderr. The `iptables` line must show the two block-page ports
(`--dport 80 ` and `--dport 443 `): without them the Pi resolves blocked names to an address no client can reach.
The `curl` must print `Domain Blocked`. A dashboard title from that port would mean the admin surface moved onto the
LAN-facing listener, where the Pi has no credential for it.

### Return the failover address to evo-x2 (proposed, not yet executed)

Queue row 3517 defines the checklist; none of it has run: the asymmetry pin (the Pi's own resolver stays
loopback-first: 127.0.0.1 MUST be first in its resolv.conf, 9.9.9.9 fallback, no search line), force the virtual IP .53
to the Pi and back, `dig` parity on both hosts. Only then is failover proven, not merely configured.

## Agent shell constraints

`ip`, `scp`, `systemctl`, `curl` and `wget` are guarded names in agent shells (typed commands are rejected at parse
time). One guarded name in a multi-probe line loses the whole line's output: one guarded name per call, or read files
instead (`/proc/net/arp` for neighbor entries). The working pattern to run anything on the Pi is a base64-wrapped
script over SSH (`ssh -n` so stdin cannot swallow the payload):

```bash
b64="$(base64 -w0 < script.sh)"
ssh -n -o BatchMode=yes -o StrictHostKeyChecking=yes root@192.168.1.151 \
  "printf %s '$b64' | base64 -d | bash"
```

Root on the Pi is reachable by key, so most Pi-side work needs no sudo at all, which sidesteps the
dead-sudo-in-agent-shells rule.

`systemctl --user -M lars@ …` goes through the user's bus and starts its broker on demand, so it is not a read when that
broker is down (2026-12-05: two such probes each produced a failed broker start). Read a user manager over its private
socket instead: `setpriv --reuid=1000 --regid=100 --init-groups env XDG_RUNTIME_DIR=/run/user/1000 systemctl --user
show-environment`. Reads work on that path; `start` and `busctl --user` are refused from it (`Operation not
permitted`), so a unit is started as the user over SSH (`ssh lars@192.168.1.151`, key-authorized) or by the session
itself.

## niri desktop

The owner wants the full niri desktop on this Pi. Stage 1 is `platforms/nixos/rpi3/desktop.nix`, imported from
`platforms/nixos/rpi3/default.nix`. It has been live since 2026-12-06 02:39 (generation 4, `261997f4e`; deploys 4 and 5,
both rc=0). What it contains:

- The `lars` account (uid 1000, wheel/video/audio, SSH keys same as root) with `hashedPassword = "!"`: no password, so
  sudo and polkit prompts cannot authenticate; access is SSH by key (root or `lars`) or the greetd autologin.
- greetd with NO greeter: it autologins `lars` straight into `niri-session` through a wrapper script. The wrapper copies
  the session's stderr into the journal (`journalctl -t niri-session`) and, when the session ends, sleeps 30 s before
  exiting, so a compositor that dies at startup cannot become a tight CPU loop; greetd then starts it again. (The 07-50
  report still words this as `dbus-run-session niri-session`; the deployed code and the wrapper fix `261997f4e` say
  plain `niri-session`, the `dbus-run-session` variant was the defect fixed above.)
- niri 26.04 from nixpkgs with a minimal config: output `HDMI-A-1` (scale 1, no forced mode), animations off, gaps 4
  with focus ring and border off, `spawn-at-startup "foot"`, and the binds `Mod+T` (spawn foot) and `Mod+Shift+E`
  (quit); `Mod+Shift+Slash` shows the hotkey overlay. `Mod+Shift+E` is a 30 s logout, not a stop: the wrapper waits and
  greetd restarts the session (whether that is the wanted logout on a single-user box is an open owner question).
- foot as the terminal (DejaVu Sans Mono size 11, bash, pad 6x6); bash over fish, an interactive fish costs more RAM per
  window.
- PipeWire plus WirePlumber, ALSA only: the Pulse and JACK compat layers are forced off, ALSA stays for the HDMI sink;
  rtkit with it.
- The xdg portal with the gtk portal only, plus `After=niri.service` drop-ins on the portal units so the backends never
  come up before the compositor.
- polkit-gnome as the session's polkit agent.
- DejaVu fonts only: default font packages off, no emoji font.
- gnome-keyring and speechd forced off (nothing uses them in stage 1).

**Trap: `systemd.services.greetd.wantedBy = [ "multi-user.target" ]` is REQUIRED.** nixpkgs wants greetd by
`graphical.target` (`greetd.nix:167`), and this host never reaches graphical.target: it has no display-manager service,
so the default target stays multi-user. Without the anchor a switch does not start greetd (deploy 4 left it enabled but
never started). Before the fix the Pi's journal showed `restart counter is at 622` from the window where greetd ran with
a session that could not come up; a fixture leg pinning the anchor is proposed so that class cannot return.

**Known limits (all open):**

- The picture on the monitor is UNVERIFIED. The Pi's Mesa vc4 driver has no GLES 3 (ZINK fails too: `Couldn't get V3D
  IDENT0`), so niri logs `failed to initialize renderer, falling back to primary gpu: software EGL renderers are
  skipped`, then `error adding primary node device … no allocator available for device`, and the DRM device is never
  added; niri 26.04 rejects software EGL devices outright (`src/backend/tty.rs:784-790` in the v26.04 source: "Software
  EGL devices … are rejected for now"). The compositor is alive and holds the Wayland socket, and per the 07-50 report
  `HDMI-A-1` is connected, enabled, dpms On with a 1920x1080 framebuffer (that supersedes the 2026-12-06 03:04 reading
  of `niri msg outputs` = `{}`), but nobody has looked at the monitor, and no `foot` process exists although the config
  says `spawn-at-startup "foot"`. Mesa 26.3.1 on the Pi ships `vc4_dri.so`; why the EGL device is software anyway was
  not determined.
- `xwayland-satellite` is missing (`error spawning xwayland-satellite`): no X11 apps until it is added.
- The way out (accept the fallback path if a desktop is actually visible, a GLES 2.1 capable compositor such as
  cage/labwc/sway, or greetd off) is the owner's call: the `docs/todo/desktop.md` row "niri on the Pi has no outputs"
  (its `niri msg outputs` = `{}` claim needs the HDMI-A-1 update).

Stages 2 and 3 (DMS, then the rest of the niri config and theme) are mapped but not implemented; part of stage 3 is
already inside stage 1 (animations and blur off, the `HDMI-A-1` output, the foot bind). The 21-18 report's Appendix A
lists the evo-x2 stack and the risks: DMS alone wants a 4G MemoryMax against 886 MiB of RAM, Helium is x86-only,
`silent-sddm` on aarch64 and `niri-unstable` aarch64 coverage are unverified. When desktop and DNS compete for RAM, DNS
wins.
