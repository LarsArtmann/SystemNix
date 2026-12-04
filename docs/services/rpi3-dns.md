# rpi3-dns: DNS failover node runbook

**Host config:** `systems/rpi3-dns.nix` + `platforms/nixos/rpi3/default.nix` (the platform module is the meat: kernel, dns-blocker, dns-failover, sops)
**Scripts:** `scripts/rpi3-flash.sh` (writes an SD card, app `nix run .#rpi3-flash`), `scripts/rpi3-deploy.sh` (deploys over SSH, app `nix run .#deploy-rpi3`)
**Secrets surface:** `modules/nixos/services/sops.nix` (consumer guards), `.sops.yaml` (recipient rules)
**Created:** 2026-12-04, from the five `docs/status/2026-12-04_*rpi3-dns*` reports; the 21-18 report is the latest word wherever they disagree

**STATE at writing (2026-12-04 21:18):** the Pi ran the bootstrap toplevel (`rjmh5gvr…-nixos-system-rpi3-dns-sd-card-27.05.20261201.c555305`); deploy 1 was in flight at 21:18 and its outcome is not recorded in these sources. The sops consumer guards, the `.sops.yaml` Pi rule and the re-encrypted secret files existed only in the worktree `/home/lars/.cache/rpi3/wt` at that time, not on master.

## Role

`rpi3-dns` is the VRRP failover peer for evo-x2's dnsblockd. Both hosts run the
same `dns-blocker` module and serve :53; clients point at the virtual IP
192.168.1.53/24 (`networking.local.virtualIP`), which keepalived moves between
them. On the Pi: priority 50, so VRRP state BACKUP with `noPreempt` (the
module maps priority < 100 to BACKUP); router ID 53; the auth password comes
from the sops template `dns-failover-env` (`VRRP_AUTH_PASSWORD`, root:root
0400); the health script `chk_dns` probes `host google.com 127.0.0.1` every
5 s (fall 3, rise 2) and a failing probe releases the virtual IP.

It is deliberately NOT a second evo-x2. The asymmetry is pinned by the render
test since 2026-10-28 (see `docs/services/dnsblockd.md`):

- No gateway/DNS lie: `gatewayEnabled` stays false, the filter proxy stays off.
  A filtered name during failover is a connection failure, not a block page.
- No dnsblockd journal (`journal.enable = false`): no WAL on the SD card.
- `dnsRateLimitPerSec = 0` (unlimited), so a failover never throttles every
  client during an evo-x2 outage.
- Different block IP: blocked names answer with 192.168.1.151 (the Pi's own
  address) instead of evo-x2's .200, so a client can tell which resolver
  answered.
- Local zones mirror evo-x2 (home.lan wildcard and records, the cloud alias
  zone as records plus forwarding), DoT forwarders 1.1.1.1 and 9.9.9.9 on
  :853, DNSSEC on, IPv6 answering off.

RAM priority when DNS and a desktop do not fit together: DNS first, then
desktop (the working proposal of the 21-18 report; the owner question was
still open at writing).

## Hardware and first-boot facts

- Raspberry Pi 3 Model B Rev 1.2 (board revision `a02082`), aarch64-linux,
  Ethernet 192.168.1.151/24 (`networking.local.piIP`), 100 Mbps full duplex,
  MAC `b8:27:eb:4e:4f:53`.
- Vendor kernel 6.18.65 from nixos-hardware's Raspberry Pi kernel expression,
  cross-compiled from x86_64 (75 min under load, 2026-12-04; the kernel can
  only be built on an x86_64 Linux host, which is why the config pins a
  cross pkgs set). Booted nixos-version at bring-up: `27.05.20261201.c555305`
  (NixOS unstable).
- Root filesystem 30 G (after the manual grow, see the defect below; 2.0 G
  used at 21:18). About 886 MiB usable RAM (`MemTotal 906856 kB`; 885 MiB
  total, 486 MiB free at 21:18). zram swap, 50 %, lz4.
- Root SSH by key only (`PermitRootLogin prohibit-password`,
  `PasswordAuthentication no`; authorized keys: lars and lars-evo-x2). There
  was no `lars` account at bring-up.
- `btop`, `dig` and crush in `environment.systemPackages`. Firewall: 22/tcp,
  53/tcp, 53/udp (keepalived adds its own `openFirewall`).
- Host key fingerprints (verify at first contact; `~/.ssh/known_hosts` on
  evo-x2 is a regular file, not home-manager managed):
  - ED25519 `SHA256:TBpNBHIamwSdXbU34PgCCNRtc4NJEjUTXBBXFBTjm7M`
  - RSA `SHA256:lNVYhg8tBraI0QmYEun3rfPW4x7GCzM20jFmG8be1cs`
  - MLDSA `SHA256:bWmk/Zuj94ZS6skkbW27md9dkdZLMauQK6J5HbVWbN4`
- Time: systemd-timesyncd against 162.159.200.1, 162.159.200.123 and
  216.239.35.0; it synchronized within the first boot.

## Known defects

### expand-root-partition fails: grow the root partition by hand

The SD image's `systemd.services.expand-root-partition` computes the partition
number with `lsblk -npo MAJ:MIN | awk -F: '{print $2}'`. util-linux 2.42.4
pads that single column to the header width, so the value arrives as `179:2  `
(two trailing blanks) and `sfdisk` answers `failed to parse partition number`.
Every fresh card boots with a 2.4 GB root. Diagnosed with its mechanism in
`docs/status/2026-12-04_19-25_rpi3-dns-first-boot-proven-on-hardware-…` §a 4;
the fix (override with the blanks stripped) is pending in
`platforms/nixos/rpi3/default.nix`.

Until it lands, grow by hand after the first boot (the live recipe of
2026-12-04 16:02, run ON the Pi; it asserts partNum 2 and the expected
geometry before touching anything):

```bash
# read start sector and disk size first, then:
echo "<start>,+,83,*" | sfdisk -N 2 --no-reread /dev/mmcblk0
partprobe /dev/mmcblk0
resize2fs /dev/mmcblk0p2
```

This card's geometry: start sector 77824, 62,333,952 disk sectors, partition 2
grown to 62,256,128 sectors, filesystem to 7,782,016 4k blocks. The scratch
script lives in `~/.cache/rpi3/grow-root.sh` on evo-x2 and has not been
promoted to `scripts/`.

### The undervoltage flag is a sticky bit, not a voltmeter

Every boot so far prints exactly one kernel line
(`hwmon hwmon1: Undervoltage detected!`, T+22 s and T+30.9 s observed) and
zero `Voltage normalised` lines. The sysfs flag
`/sys/class/hwmon/hwmon1/in0_lcrit_alarm` (driver `rpi_volt`, the
raspberrypi-hwmon driver) reads 1 at every sample, 12 of 12 in one window,
because the driver latches the firmware's sticky undervoltage bit (bit 16 of
`RPI_FIRMWARE_GET_THROTTLED`, polled every 2 s): it is a "has occurred" bit.
Judge the power state by counting kernel lines, one `detected` and zero
`normalised` per boot means the detector latched in every window since boot;
do not treat the flag's 1 as a present undervoltage.

Unverified: whether the 6.18.65 kernel carries this driver revision (the
provenance was read from torvalds master only). There is no `vcgencmd` on the
Pi; `nix shell nixpkgs#libraspberrypi -c vcgencmd get_throttled` would read
the raw bits (`0x1` now against `0x10000` since boot) and settle it. Proposed,
never run. The Pi was powered from evo-x2's USB at bring-up; the owner power
cycled it between 19:29 and 20:05 after a possible power fix and the detector
reported the same picture. 51 °C was measured at 19:29.

### Smaller quirks

- The clock starts at the image epoch (2026-11-05 14:25:21) until the first
  NTP jump, so `uptime` lies (it showed 29 days) and the journal holds two
  clock domains. Date-qualify journal reads across the jump.
- The Pi kernel has no PSI (`/proc/pressure/*` absent in the bootstrap image).
- The mini-UART console driver fails to probe (`-EINVAL`); whether `ttyAMA0`
  works is untested. HDMI shows the text console.
- The bootstrap image's resolv.conf names 127.0.0.1 first while nothing
  listens on 53 yet (every lookup fails once, then falls back to 9.9.9.9).
- Uninvestigated: something wrote 25 MB to `/` in 48 min on the fresh card;
  the journal is only 8 MB, so it is not the journal.

## Secrets

- The Pi is a recipient of exactly two sops files:
  `platforms/nixos/secrets/dns-failover.yaml` and
  `platforms/nixos/secrets/dnsblockd-certs.yaml`. The first rule in
  `.sops.yaml` grants exactly those two (to evo-x2 and the Pi); it must stay
  first, the first matching rule wins.
- It declares exactly three secrets plus one template: `dnsblockd_ca_cert`
  (0444, public material), `dnsblockd_ca_key` (0400), `vrrp_auth_password`,
  and the `dns-failover-env` template. A fixture leg in
  `tests/test-dns-blocker-render.nix` pins that exact set.
- The Pi holds the dnsblockd CA PRIVATE key on purpose: the failover peer
  terminates TLS for the block page while evo-x2 is down (owner decision,
  2026-12-04). Reverting the recipient is one `updatekeys`; a real revocation
  needs a CA rotation, because git history keeps the version that carries
  this recipient.
- Every secrets file block in `modules/nixos/services/sops.nix` is wrapped in
  `lib.optionalAttrs (svcEnabled "<service>")`, so a host without the
  consumer neither declares the secret nor needs to decrypt the file. New
  blocks must carry the guard of their consumer.
- The Pi's sops age identity is derived from
  `/etc/ssh/ssh_host_ed25519_key` via `ssh-to-age`. The public key
  `age1avvpvy5kky6vu40sp4rq268k3st7mselxzkmyr43848med2l9u9s432k3q` sits in
  `.sops.yaml` as `&rpi3-dns`; the comment there explains the rederive: a new
  installation mints a new host key, so re-derive the anchor, replace it, and
  run `sops updatekeys` on the two files.
- Rules: never put a secret value on a command line. Re-encrypt from an
  unprivileged shell with the identity in `SOPS_AGE_KEY` in RAM only, never
  sops behind sudo (the sudo journal recorded the identity seven times before
  the rule; see `docs/agents/secrets.md`). Prove a re-encryption by md5 over
  the `ENC[…]` blobs plus MAC equality, never diff a whole secret file into a
  transcript.

## Operating procedures

### Flash a new card

```bash
nix run .#rpi3-image            # full image; its VRRP secret decrypts only
                                # once the Pi's host key is a sops recipient
nix run .#rpi3-bootstrap-image  # first-boot image: DNS failover, blocker and
                                # sops OFF, so no secret is needed up front
nix run .#rpi3-flash -- <image> [device-by-id] [--yes] [--dry-run]
```

`rpi3-flash` refuses anything that is not an SD card (udev
`ID_DRIVE_FLASH_SD`), a card with a mounted partition or active swap, and a
card smaller than the image. It zeroes the first and the last MiB, writes,
then reads the bytes back from the media (O_DIRECT) and compares. It needs
root and self-elevates; `--dry-run` needs neither, `--yes` is required
without a TTY. Do not boot a card that fails the read-back.

### Bring up a fresh card

1. Boot the Pi on Ethernet and wait for 192.168.1.151.
2. Verify identity before trust: check the ARP entry's MAC, then
   `ssh-keyscan` plus `ssh-keygen -lf` against the three fingerprints above;
   replace a stale `known_hosts` entry with `ssh-keygen -R` first.
3. Grow the root partition by hand (defect above). The card holds nothing
   unique; a reflash costs about 4 minutes.
4. Derive the age recipient from the Pi's host key, register it in
   `.sops.yaml`, re-encrypt the two files, then deploy the real config.

### Deploy

```bash
nix run .#deploy-rpi3 -- [switch|boot|test|build|dry-activate] [flake-url]
```

Builds on this host, copies the closure over SSH to `root@<piIP>` (the
address comes from the config, one source of truth; `RPI3_TARGET=user@host`
overrides), switches, and then runs a post-switch probe (unit states,
`MemoryCurrent`, resolv.conf, two `dig` answers, NTP). The flake attribute is
`rpi3-dns`; `.#pi3` does not exist. The raw equivalent:

```bash
nixos-rebuild switch --flake <tree>#rpi3-dns \
  --target-host root@192.168.1.151 --build-host localhost --no-write-lock-file
```

### Verify after a deploy

```bash
nixos-rebuild list-generations
systemctl is-active dnsblockd keepalived sops-install-secrets
journalctl -b -u sops-install-secrets
dig +short home.lan @127.0.0.1
dig +short example.com @127.0.0.1
systemctl show dnsblockd -p MemoryCurrent
journalctl -k | grep -i voltage
```

Reads: `MemoryCurrent` against the 768M `MemoryMax` envelope (GOMEMLIMIT is
576MiB, 75 % of the ceiling); keepalived reports BACKUP; the voltage grep
shows one `detected` and zero `normalised` lines per boot (see the defect
section for what that does and does not mean). `btop` is installed for
watching the box.

### Return the failover address to evo-x2 (proposed, not yet executed)

Queue row 3517 defines the checklist; none of it has run: the asymmetry pin
(the Pi's own resolver stays loopback-first: 127.0.0.1 MUST be first in its
resolv.conf, 9.9.9.9 fallback, no search line), force the virtual IP .53 to
the Pi and back, and `dig` parity on both hosts. Only after that checklist
passes is failover proven, not merely configured.

## Agent shell constraints

`ip`, `scp`, `systemctl`, `curl` and `wget` are guarded names in agent shells
(the typed command is rejected at parse time). One guarded name in a
multi-probe line loses the whole line's output, so keep one guarded name per
call or read files instead (`/proc/net/arp` for neighbor entries). The
working pattern to run anything on the Pi is a base64-wrapped script over
SSH (`ssh -n` so stdin cannot swallow the payload):

```bash
b64="$(base64 -w0 < script.sh)"
ssh -n -o BatchMode=yes -o StrictHostKeyChecking=yes root@192.168.1.151 \
  "printf %s '$b64' | base64 -d | bash"
```

Root on the Pi is reachable by key, so most Pi-side work needs no sudo at
all, which sidesteps the dead-sudo-in-agent-shells rule.

## Planned: niri desktop

The owner wants the full niri desktop on this Pi; it is mapped but NOT
implemented. The 21-18 report's Appendix A lists the evo-x2 stack, the three
ordered stages for the Pi (session with display manager, then DMS, then the
niri config and theme) and the risks: DMS alone wants a 4G MemoryMax against
886 MiB of RAM, Helium is x86-only, `silent-sddm` on aarch64 and
`niri-unstable` aarch64 coverage are unverified. Until stage 1 lands, HDMI
shows the text console. When desktop and DNS compete for RAM, DNS wins.
