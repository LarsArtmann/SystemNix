# broadwell: the Latitude E5450 laptop at the desk (runbook)

**Host config:** `systems/broadwell.nix` (host assembly) + `systems/broadwell-modules.nix` (the module list per profile) + `platforms/nixos/broadwell/default.nix` (the core config, options `broadwell.staticAddress.enable`, `broadwell.crush.enable`) + `platforms/nixos/broadwell/desktop.nix` (labwc, Helium, foot, greetd) + `platforms/nixos/broadwell/hardware.nix` (labelled disk geometry and the boot loader) + `platforms/nixos/broadwell/home.nix` (the primary user's Home Manager home) + `platforms/nixos/broadwell/forgejo-runner.nix` (the Forgejo Actions runner, option `broadwell.forgejoRunner.enable`) + `platforms/nixos/broadwell/watchdog.nix` (the off-box watchdog for evo-x2, option `broadwell.watchdog.enable`)
**Deploy app:** `nix run .#deploy-broadwell -- [switch | boot | test | build | dry-activate | verify]` (`scripts/broadwell-deploy.sh`; `verify` feeds `scripts/broadwell-verify.sh`)
**Check door:** `nix run .#check-on-broadwell -- <check> [check ...]` (`scripts/broadwell-check.sh`; [A check on the laptop](#a-check-on-the-laptop))
**Created:** 2026-12-11, in tree. **Installed:** 2026-12-12. The static address, the ai-meter client key and the AI route (2026-12-13) are in the tree and under test; whether the machine runs them is what `verify` says. The Forgejo runner is live since 2026-12-16 and the boot default since generation 4 (2026-12-17; [The runner](#the-runner)). The off-box watchdog is live and armed since generation 17 (2026-12-29; [The watchdog](#the-watchdog)).

## Role

A laptop for the desk: SSH for the owner, a light desktop, and crush for the primary user. Used like a server since
2026-12-15: it runs with its lid closed ([Desktop](#desktop)). Since 2026-12-16 it is a second Forgejo Actions runner
for evo-x2's Forgejo ([The runner](#the-runner)). What the laptop is for was ruled on 2026-12-28: CI before evo-x2 takes
it, the off-box watchdog of evo-x2 and of the LAN's DNS (live since 2026-12-29, [The watchdog](#the-watchdog)), and a
calm disk with KVM for checks that evo-x2 defers during a storm ([A check on the laptop](#a-check-on-the-laptop)). The machine is a Dell Latitude
E5450: Intel Core i5-5300U (Broadwell, 2 cores / 4 threads), 8 GB RAM, a Samsung SSD 850 EVO 500 GB on SATA, Intel HD
Graphics 5500 for the panel, a GeForce 830M dGPU that is parked (nouveau blacklisted), an Intel Wireless 7265 for WiFi
and Bluetooth, UEFI boot. The desktop is the Raspberry Pi 3's (labwc + Helium + foot), re-sized for 8 GB.

| Posture           | Option                                                          | What runs                                                                                                                                                                 |
| ----------------- | --------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| desktop (default) | `broadwell.desktop.enable = true` in the `system` profile       | greetd autologin for `lars`, labwc, Helium, `foot`, PipeWire                                                                                                              |
| crush             | `broadwell.crush.enable = true`                                 | the NUR build, a Home Manager home whose rc comes from crush-config, the daily provider-catalog timer, and the ai-meter client key once it is armed                       |
| runner            | `broadwell.forgejoRunner.enable = true` in the `system` profile | one Forgejo Actions runner for evo-x2's Forgejo (`forgejo-runner-broadwell.service`): label `broadwell`, one job at a time, started by a timer and in no boot transaction |
| watchdog          | `broadwell.watchdog.enable = true` in the `system` profile      | `broadwell-watchdog.service` and `.timer`: one run a minute that pages Discord when evo-x2 or the LAN's DNS stops answering, with the webhook as a credential             |

Deliberately absent: DankMaterialShell, Quickshell, steam, every AI server, the evo-x2 service catalogue, any monitoring of itself,
and every provider key. This box holds no provider key (owner ruling 2026-12-12): its AI calls go through evo-x2's
ai-meter, see [The client key](#the-client-key) and [The AI route](#the-ai-route).

## Identity facts

- **Name:** `broadwell`, domain `home.lan`. The kernel carries the short name; `broadwell.home.lan` is what the dnsblockd
  nodes hand out (`hostRecords.broadwell` in `platforms/common/dns-local.nix`). avahi publishes `broadwell.local` too.
- **Address:** static on the wired jack, 192.168.1.47, and it has one source: that DNS record. `broadwell.lanAddress`
  is read-only and defaults to it; `broadwell.staticAddress.enable` makes NetworkManager's profile `broadwell-lan`
  (manual, the LAN prefix and gateway from `networking.local`, both dnsblockd nodes as resolvers, and no
  NetworkManager-made DHCP profile beside it). Wifi stays on DHCP: a laptop roams, the cable does not. A new address
  is one line in `dns-local.nix`, then a deploy.
- **Users:** `lars` (uid 1000, `wheel`, plus `video`, `audio`, `networkmanager` while the desktop is on) and `root`,
  both key-only (`hashedPassword = "!"`, the two keys rpi3-dns and kaby also authorise). `mutableUsers = false`,
  `security.sudo.wheelNeedsPassword = false`, `PasswordAuthentication = false` on sshd.
- **Swap:** zram only (`memoryPercent = 50`, zstd), no disk swap (`swapDevices = [ ]`).
- **Disk:** unencrypted by owner decision. ZFS is disabled (`boot.supportedFilesystems.zfs = mkForce false`).
- **stateVersion:** `27.05` (the nixpkgs pin's release at install time; the other small hosts carry 25.11).
- **Desktop login:** the desktop logs `lars` in without a password (greetd autologin). SSH stays key-only.
- **Keyboard:** German (`broadwell.keyboardLayout`, see [Desktop](#desktop)); the text consoles and the labwc session
  both take it from that one fact.
- **Fingerprint reader:** a Broadcom BCM5880 with a swipe sensor (`0a5c:5804`), without a driver: libfprint lists no
  device of that vendor, and nothing binds to it on this machine (no hidraw node; read on 2026-12-15). There is nothing
  to enable here; a reader that libfprint supports, plugged into USB, would be the way to `fprintd`.

## Install

Installed in the night of 2026-12-12 (02:07 to 03:34) from the stock NixOS 24.11 live image, with a phased script
run over ssh. The record, the logs and a replayable procedure are in
`/mnt/pool/archive/finn-2019-laptop-nixos-install-2026-12-11/` (`README.md` there): read it before a reinstall.

| Partition | Size      | Filesystem | Label             | Mounted as |
| --------- | --------- | ---------- | ----------------- | ---------- |
| 1         | 1024 MiB  | FAT32      | `broadwell`       | `/boot`    |
| 2         | 464.8 GiB | btrfs      | `nixos-broadwell` | `/`        |

The shape of it, which is what the configuration depends on:

1. Guards on the installer: the right disk by size and model, nothing mounted, no swap on it, mains power.
2. Erase and make the two partitions; the ESP's label is the bare hostname because a FAT label is 11 characters.
3. Import the closure: `nix-store --export $(nix-store -qR <toplevel>) | zstd` on evo-x2, piped into
   `nix-store --store /mnt --import` on the installer. The installer's own store is RAM-backed, so nothing is built there.
4. `nixos-install --system "$toplevel" --root /mnt --no-root-password --no-channel-copy`, then the proof.
5. The firmware entry: `efibootmgr -c -d /dev/sda -p 1 -L "Linux Boot Manager" -l '\EFI\systemd\systemd-bootx64.efi'`,
   first in the boot order. `nixos-install` runs `bootctl` inside a chroot, where it skips the EFI variables.

The installed config mounts **labels, not UUIDs** (`hardware.nix`), so the two labels `nixos-broadwell` and
`broadwell` ARE the contract. `--no-root-password` is correct: root is key-only.

The stick the installer ran from (a SanDisk with the 24.11 image, `nixos-gnome-24.11-x86_64`) can be pulled once the
machine runs from its own disk: nothing of the installed system is on it. Checked on 2026-12-15: not mounted, root,
`/nix/store` and `/boot` on the internal Samsung SSD, swap in zram, and the firmware's first boot entry the Linux Boot
Manager of the internal ESP.

## Deploy

The laptop builds its own toplevel (owner direction of 2026-12-16: evo-x2 is overloaded, and a deploy must not add
to it). The app copies the flake and the inputs of its lock to the laptop first (`nix flake archive`; an input that
needs credentials is fetched here, not there), then runs `nixos-rebuild --build-host root@<address>`: the derivation
is evaluated on this host, its closure copied to the laptop (3362 paths the first time) and built there. What stays
on this host is that one evaluation, about a minute. `BROADWELL_BUILD_HOST=here` builds on this host and copies the
closure, the way it was before; `BROADWELL_BUILD_HOST=user@host` names another machine. The checks run on the laptop
the same way: `nix flake archive --to ssh://root@192.168.1.47 --json .` prints the source's store path, and
`nix build <that path>#checks.x86_64-linux.broadwell-config` runs there.

```bash
nix run .#deploy-broadwell -- test                   # activate, the old system stays the boot default
nix run .#deploy-broadwell -- verify --any-system    # every check of the installed machine
nix run .#deploy-broadwell -- switch                 # the same system, now the boot default
ssh root@192.168.1.47 systemctl reboot
nix run .#deploy-broadwell -- verify                 # EXPECTED pins the toplevel; add --calls for two real calls
```

Why five steps: `test` proves the activation while the previous generation is still what boots; `verify` is read
while the person who deployed is still there; `switch` only moves the boot default; the reboot is what proves the
boot-time half (the address before anything resolves, the key rendered at boot, crush's gate); the last `verify`
proves the booted system against the configuration's toplevel.

Three rules of 2026-12-18, each paid for once. **Deploy and verify from a clean worktree** (`git worktree add --detach

<dir> <commit>`): the main tree is shared with every other session, and a `flake.lock` another session had open made
`verify` expect another toplevel than the machine ran. **A new section of the verify script is run once against the
live machine, read-only, before the deploy that is to prove it**: the NetBird section's first run failed a healthy
laptop on a WireGuard interface's `unknown`, one `cat` away. **Check a script after every scripted edit, before it is
staged** (`bash -n`, then its scenario legs): the auto-commit daemon commits a broken file within minutes, and two of
master's commits of 2026-12-18 did not parse.

**How the first one went (2026-12-15, now generation 2).** It ran from a clean worktree of commit `4c398290f`, because other
sessions were mid-edit in the main tree; the system it built, `xql3hfphgd1ddr8bj10a1arzm3pn7mps`, was the same derivation from both
trees. `test` copied 55 paths and activated in 4 s. The first `verify --any-system` FAILED on five lines (four causes), none of them about the
machine's configuration: three causes were defects in the verify script, in sections no VM runs (lars' commands began in root's home,
where crush 1.0.0 exits; the shell check's pattern matched no real passwd line; the ledger request named stdout by a path, which
curl 8.23.0 refuses), and one was a profile NetworkManager had made for itself while `test` restarted it. Both are pinned by
`checks.broadwell-deploy` now. The second verify passed with 66 lines, `switch` passed, the reboot took 35 s, and `verify` against
the pinned toplevel passed with 67. `--calls` was dropped once by a full z.ai (429 after the door's 270 s, 51 calls waiting)
and passed at 13:07: the completion with 200 in 137 s, the headless `crush run` with `RC-OK` in 249 s.

**How the second one went (2026-12-15 19:27 to 20:01, now generation 3).** It carried the German keyboard
(`platforms/nixos/broadwell/keyboard.nix`) on top of commit `d04043852`, again from a worktree: that commit plus the six
files of the change, staged. `test` took 39 s, `verify --any-system` passed with 69 lines on the activated system, `switch`
passed, the reboot took 25 s, and `verify` against the pinned toplevel passed with 70. The first verify of that evening
FAILED on one line, a check that was two hours old: it read every process's environment, printed 133 error lines, and
named a remedy that does not work (the two traps about `/proc` and greetd below).

**How the runner's deploys went (2026-12-16, 17:36 to 19:45).** Three `test` runs, each built on the laptop. The
first (17:36) exited 0 and activated a system that called itself armed and declared no token: the secret's
declaration sat beside the runner's `lib.mkIf`, where the module system reads a condition and a content and
nothing else. The second (19:15) rendered the token, and the unit failed twice over: systemd had ignored the ten
`path=` lines of the unit file (a `path` is the service's, not its `serviceConfig`'s), so a job would have found
no tool; and the register leg looked for a YAML line where sops-nix had written the bare token. The third (19:44)
registered the runner at 19:45:22 (`declared successfully`, labels `[broadwell]`), and `verify --any-system` passed
with 93 lines and no failure. Each defect is pinned since: the secret's declaration and the PATH in the config
check, the two shapes of the token in the registration leg, the PATH on the real unit in the verify script.

**How the fourth deploy went (2026-12-17 10:38 to 10:45, generation 4).** From a clean worktree of commit `de874f3f4`, after the
four checks had run on the laptop from that commit's archive (`broadwell-config` rc 0; `broadwell-deploy` 185 passed, 0 failed;
`broadwell-runner` rc 0 in 8.6 minutes; `broadwell-boot` rc 0, 34 checks after each boot). `test` took 55 s and activated
`jcz17y5w7rjl9j26wjijp6hi4cfmsdfi`: the switch removed the token file and restarted the runner on the identity alone. The trim of
06:16 that morning had failed on the old unit (the mount defect, [Traps](#traps)); one run of the new unit, by hand, ended in
success. `verify --any-system` passed with 93 lines, `boot` took 16 s, the reboot 50 s. Right after the boot the runner was
inactive, as it must be; its timer started it 2 minutes and 2 seconds after the boot (10:44:54: `the identity is present,
nothing to do`, then `declared successfully`), and `verify` against the pinned toplevel passed with 94 lines, after its wait for
that start. A `switch` by another session followed at 11:03 (generation 5, built on the laptop from the main tree; it cycled
`polkit.service` only, the runner unit kept running, and a `verify --any-system` at 11:05 passed with 93 lines): the system
that booted is generation 4.

**How the window's and the client's deploys went (2026-12-17 22:17, generation 7; 2026-12-18 15:30 and 16:29,
generation 8).** Both from clean worktrees, after the checks had run. The window (`ecfd0d24c`): `verify --any-system`
passed with 97 lines, and the unit was started by hand in the running session and photographed; the owner's reboot of
2026-12-18 06:47:24 was the first boot into it (the window's ghostty is pid 1138, started 06:47:36). The client
([NetBird](#netbird)): `test` at 15:30 from `67240799f` took four minutes (the laptop builds netbird itself) and
enrolled the machine; `switch` at 16:29 from `8c00252c2` made generation 8 the default (`ybqq2ppq2y6x9831cpn3dm8g04v28zhb`),
and `verify` passed with 106 `ok`. A third `switch` at 20:37 (`46ddec35f`, generation 9) brought the watch; the read-only
`verify` before it passed with 106 `ok` on the generation of before (the new lines said what was not there yet); the
reboot of 20:38:17 reached `Startup finished` in 30 s, and `verify` against the pinned toplevel passed with 109 `ok`. On
2026-12-19 followed generation 10 (00:57:50, another session's deploy of master), generation 11 (09:25, the watchdog's fix
built in a clean worktree) and generation 12 (11:10, master at `0c5377d6b` after all four checks; `verify` against the
pinned toplevel passed with 110 `ok`, with `--calls` 112).

Before the first byte is copied the app evaluates the configuration once and prints what it found: the address, whether
the client key is armed, the door, the LAN profile. It stops, with nothing copied, on: a configuration that does not
evaluate; no static profile `broadwell-lan`; a machine it cannot reach; an armed key whose recipient the machine's
live SSH host key does not derive (the public key only, `ssh-to-age`); an armed registration token (the same
proof); a flake it cannot copy to the build host.

**Exit codes:** 0, the action is done and, after a switch, the machine answered the probe again; 1, refused, or
`verify` found the machine wrong; 3, `nixos-rebuild` exited 0 and the machine did not answer the probe afterwards (it
may be restarting its network or sshd, or it may be stuck: check it by hand, and `nixos-rebuild switch
--rollback` on the laptop puts the previous generation back; the app itself has no rollback action); any other
code is `nixos-rebuild`'s own. Every login ends by itself when the machine stops
answering (60 s without a reply); the copy of the closure has no time limit.

A machine whose host key is not the one this user's `known_hosts` holds for its address is refused by name, with
what to do: an installer stick booted there leaves its own key behind. That stood on evo-x2 from 2026-12-11 to
2026-12-14 for this machine (the stick's key for 192.168.1.47, accepted at first contact) and would have stopped
the first deploy at `Host key verification failed`. Read the machine's key on its console
(`cat /etc/ssh/ssh_host_ed25519_key.pub`), compare it, then `ssh-keygen -R 192.168.1.47` and add its line. The
installed system's key is the one that derives the anchored recipient; a `ssh-keyscan` of the address proves
nothing.

`BROADWELL_TARGET=user@host` overrides the target; `BROADWELL_BUILD_HOST` the machine that builds. The manual form,
with none of those guards:

```bash
nixos-rebuild switch --flake .#broadwell --target-host root@192.168.1.47 --no-write-lock-file
```

**Rollback:** `ssh root@192.168.1.47 nixos-rebuild switch --rollback`, or pick the previous generation in the
systemd-boot menu, which needs no network. The client key on evo-x2 is untouched by either: the old generation's
crushrc has the same route.

**Reading the meter:** the calls are evo-x2's, under the client's name:
`curl -s localhost:8108/metrics | grep 'ai_meter_requests_total{client="crush-broadwell"'` on evo-x2, before and
after `verify --calls` (the series of this client exist since its first call, on 2026-12-15).

### What verify proves

`scripts/broadwell-verify.sh` runs on the machine, as root, fed on stdin with the configuration's own facts (the same
one evaluation: nothing is spelled out a second time). It changes nothing. One line per check (`ok`, `FAIL`, `info`),
and the last line is the verdict: `VERIFY PASS` or `VERIFY FAILED`, the exit code 0 only for a pass.

| Section                    | What holds when every line is ok                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| -------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `system`                   | the running toplevel is the configuration's (`EXPECTED`, unless `--any-system`); short and fully qualified hostname; no unit failed; the journal's errors listed; the console keymap is `de-latin1` and the second console holds the German map                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| `units`                    | sshd, NetworkManager, `acpid` and `broadwell-lid-backlight` (the lid handler, see [Desktop](#desktop)) and `home-manager-lars` are active                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| `key`                      | armed: `/run/secrets/ai-meter-client-key` exists, `lars users 0400`, not empty, readable by lars. Unarmed: it does not exist. Either way: no file under `/run/secrets` is named like a provider key, and no file there, in lars' crushrc or in crush's configuration files holds a key of a provider's shape (`sk-`, `AIza`, `ghp_`, the z.ai form)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| `route`                    | lars' crushrc and crush.json are rendered; the crushrc carries the body-checked gate and routes zai and gemini through the door with the client key; the rc loads (`crush models`, exit 0); as lars under a TTY, both providers read "not configured" while the door is closed, and configured when it is open                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| `runner`                   | the unit is active (read after a wait of up to 150 s for the timer's start, which is what starts a runner after a reboot); the identity pair is written (0400, root's, no `.runner` beside it) and the daemon declared itself at the Forgejo with no error in its last five minutes (it repeats an error it still has every two seconds; older ones since its last declaration are listed as information); the rendered connection exists, is for its owner alone, names the Forgejo and the labels (none of evo-x2's while the laptop does not share them; both when it does; never `evo-x2`); a job finds nix, go, git, nodejs and curl on the unit's PATH; nix builds one derivation at a time with four threads; the cache tree is root's, setgid, of the runner's cache group; the ensure timer and the trim timer are active and the last trim succeeded; a declared registration token is rendered for root alone (0400), and after the registration none is declared; or, with neither a token declared nor an identity written, the unit is inactive and not failed |
| `door`                     | the door's name resolves here; lars' curl gets the health body, which is also the proof that the system bundle trusts the certificate; armed: no key gets 401 and the rendered key gets 200 on `/v1/stats`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                   |
| `network`                  | the default route leaves by the wired device; its permanent MAC did not change; `broadwell-lan` is active on it with the declared address, gateway, method and resolvers; no `Wired connection N`; each resolver is in `/etc/resolv.conf`; `broadwell.home.lan` resolves                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| `disk`, `boot`, `hardware` | root is btrfs labelled `nixos-broadwell`, `/boot` vfat labelled `broadwell`, btrfs reports no device errors, zram swap; systemd-boot on the ESP with nixos entries, Linux first in the firmware boot order; i915 drives the panel and nouveau stays unloaded (battery, backlight, wifi and rfkill are reported); the lid state is readable and the lid handler's last run succeeded (laptop only)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| `desktop`                  | lars exists with fish, root and lars have no password, lars may sudo without one; crush runs as lars; the labwc session is up with a Wayland socket, `foot`, the Helium user service and the German layout (laptop only: the VM has no GPU); the btop window is up: its unit is active, and `sudo btop --update 500` runs as root under the window's ghostty (never counted: the btop of an ssh session of the owner's)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| `netbird`                  | the daemon is active and the machine is connected: mesh address and name, control plane and signal connected, relays available, the peers listed and one of them (evo-x2) asked with one ping (its silence is information); the client's command names the control plane; `nb-broadwell` is up (`unknown` is a WireGuard interface's own word for it); the client routes none of the machine's traffic and manages no DNS (the LAN's subnet is reached by the cable alone); while the enrollment key is armed, it is rendered for root alone and the login unit is not failed; the watchdog's timer is active and its last run did not fail, what it alerted this boot is listed, and its last run read the daemon connected as this section does (no read yet is information; a read of anything else, six minutes old or more on a connected machine, is a failure). A machine that was never logged in says `not enrolled yet` (information); one that was, and is not connected, fails                                                                                   |
| `CALL=1`, `CRUSH=1`        | one tiny chat completion through the door with the rendered key, and one headless `crush run` as lars, both on zai (`--calls`); a 429 whose body names the concurrency limit is evo-x2's full ai-meter, which verify says in a line of its own. Measured on 2026-12-15: the completion is a few tokens, the headless `crush run` sends about 25,000 prompt tokens and makes a side call on glm-5-turbo, and neither model has a price row                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |

`CHECKS="system units key route network"` names the sections (an unknown name fails); the VM test runs exactly those
five, so `door`, `hardware`, `desktop` and the two calls are proven only on the laptop. `runner` is the sixth: the
runner's VM test runs it, and it runs on the laptop. `netbird` is the seventh: its VM test runs the refusals in an
armed guest that has no control plane to reach (the boot that does not wait, the retry, the control plane on the
command line, the watchdog's decisions), the data plane's ping has its stand-in legs, and the section runs on the
laptop. `watchdog` is the eighth: its scenario suite runs the script's decisions against commands that answer from files, and the section runs on the laptop. A missing or malformed input is named as the caller's mistake
before anything is read.

## Desktop

What the labwc session gives:

- `foot` on W-Return; a `foot` is also started by the session's autostart.
- Helium on W-b and from the Super menu (`systemctl --user start helium.service`).
- Volume and brightness keys via `pamixer` and `brightnessctl` (raise, lower, mute; +5%, 5%-).
- Poweroff on the power key (`XF86PowerOff`).
- A German keyboard: the built-in one is QWERTZ, and both places that read a layout take that from one fact,
  `broadwell.keyboardLayout` (`platforms/nixos/broadwell/keyboard.nix`, owner 2026-12-15).

**The keyboard.** The text consoles run the map `de-latin1` (`console.keyMap`, loaded on every console and in the
initrd's shell), and the labwc session starts on `de` with a 105-key model: `~/.config/labwc/environment` carries
`XKB_DEFAULT_LAYOUT=de` and `XKB_DEFAULT_MODEL=pc105`, which labwc reads before it builds its keymap, so `foot`, Helium
and XWayland get the compositor's map. `services.xserver.xkb` plays no part here: no X server runs on this box. The
session's half takes effect with the next session (log out from labwc's menu: greetd starts a new session about 30 s
later, as after a reboot); the console's half with the switch. Do not `systemctl restart greetd` for it: the running
session is not part of that unit and survives it, and greetd starts a second compositor on the same seat (seen on
2026-12-15; a reboot ended it). `verify` proves both: the console in the `system` section (in the VM too), the
session in the `desktop` section (laptop only). A US keyboard plugged into USB gets the German map too.

**The lid** (owner, 2026-12-15: the laptop is used like a server): closing it changes nothing for the machine, on AC
as on battery, and only the panel goes dark. `platforms/nixos/broadwell/lid.nix` has logind ignore the switch
(`services.logind.settings.Login.HandleLidSwitch` and `HandleLidSwitchExternalPower` are `ignore`) and runs one
script, `lid-backlight`, from acpid on every lid event. Closing it turns the backlight off and keeps its value under
`/run/broadwell-lid-backlight` (gone at the next boot); opening it gives that value back. The same script runs once at
boot (`broadwell-lid-backlight.service`), so a machine started with the lid closed never lights the panel. Read what it
did: `journalctl -b -u acpid -u broadwell-lid-backlight` (every run logs one line per backlight: off with the value it
keeps, or back to that value). The script is proven against fake trees by `checks.broadwell-config` and runs in the VM's boot.
**Tried on the laptop on 2026-12-15, with one gap.** After the activation the handler was run by hand with a false lid state and
the real backlight: closed gave brightness 0, `bl_power` 4 and the saved value 937; a second closed event kept 937; open gave
937 back and removed the saved file. acpid loaded the rule, `logind.conf` carries the two lines, and after the reboot the boot run
ended in success. **Not seen yet: a real lid movement**, the ACPI event from the kernel to acpid. Close the lid, wait a few
seconds, open it, then read `journalctl -b -u acpid`: `lid closed: backlight intel_backlight off (it was N)` and
`lid open: backlight intel_backlight back to N`, and `uptime` must have grown across it (no suspend).

**The btop window** (owner, 2026-12-17: "by default the desktop always has `sudo btop` inside a ghostty shell open in
fullscreen and updating every 500ms"). `desktop.nix` runs one user unit of lars, `btop-window.service`:
`ghostty --fullscreen=true -e sudo btop --update 500`. labwc's autostart starts it at every session start, and
nothing else does (it is in no target), so a compositor that died and was restarted by greetd gets its window again;
`reset-failed` goes first, because a start without a display would use up the start limit (5 in 600 s). The unit is
`Restart = always`, `RestartSec = 3`, and part of the graphical session (the session's end stops it). `sudo` asks for
no password on this box (btop reads the sensors and the disk as root). `broadwell.desktop.btopWindow.updateMs` (500)
is the one fact the unit, the config check and `verify` read: btop's `--update` in milliseconds, on the command line
of every start. Two things learned on the way: a window opened later comes to the front of a fullscreen one in labwc
0.20, so the window is behind whatever is open and back when it closes; and lars' own manager cannot signal the
root-owned `sudo` and `btop` under the window (`systemctl --user kill --signal=SIGTERM --kill-whom=all
btop-window.service` says "Access denied"), but the ghostty dies all the same and the unit starts again (2026-12-17:
`activating` after 1 s, `active` after 6 s). To close it for a session: `systemctl --user stop btop-window.service`;
it returns with the next login. It is the boot default since generation 7 (2026-12-17 22:17), started by hand in the
running session at 22:13 and proven by a screenshot of the panel. The first boot into it was the owner's reboot of
2026-12-18 06:47:24: the window's ghostty is pid 1138, started twelve seconds after the journal's first line, and the
screenshot of 16:38 that day shows the fullscreen btop after 9 h 50 m and two switches. `verify`'s `desktop` section reads the window's process tree
(`ghostty` (lars) -> `sudo` -> `sudo` -> `btop` (root)), its rate and its unit state, and never counts the btop of an
ssh session of the owner's as the window's.

Memory limits (`desktop.nix`): the session slice `user-1000` has `MemoryHigh = "4G"`, `MemoryMax = "6G"`; the Helium
user service has `MemoryHigh = "2G"`, `MemoryMax = "3G"`; neither may use swap (`MemorySwapMax = 0`).

For a password prompt instead of autologin, replace the greetd session with a greeter; that is out of scope here.

## Benchmark

Two runs of this machine are recorded in [`bench/results/finn-2019-laptop/`](../../bench/results/finn-2019-laptop/):
on the NixOS 24.11 installer, before the disk was erased, and on this system about fifty minutes after its first
boot (the desktop was up). [`bench/README.md`](../../bench/README.md) says what a run directory holds, how a run
is made, and when two runs may be compared. The second run's README holds the comparison: CPU, memory, crypto and
compression agree within 5.2% except `sysbench threads`; the UnixBench composite score is 21% and 27% lower; the
fio reads are 1.9 to 3.6 times faster. In the tree both runs read `<redacted>` where the pool archive holds this
machine's serial numbers and UUID (`bench/redact-run.sh`).

## The client key

crush's key on this box is not a provider key: it is the ai-meter client key `crush-broadwell`, the same value on both
hosts, in the repo encrypted only.

| Where                                             | What                                                                                                                                                                    |
| ------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `.sops.yaml`                                      | `&broadwell`: the laptop's age recipient, `ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub` run on the laptop                                                            |
| `platforms/nixos/secrets/ai-meter-broadwell.yaml` | `client_key`, encrypted for `*evo-x2` and `*broadwell`: its own rule, ahead of the generic one                                                                          |
| evo-x2                                            | `services.ai-meter.clients.crush-broadwell` (`platforms/nixos/system/configuration.nix`): the proxy authenticates against it; interactive priority, a person is waiting |
| broadwell                                         | `sops.secrets.ai-meter-client-key`: `/run/secrets/ai-meter-client-key`, `lars` `users` `0400`, decrypted at activation with the SSH host key                            |

**Armed** means the module, at evaluation, finds the `.sops.yaml` anchor's recipient among the encrypted file's
recipients (`broadwell.crush.clientKeyArmed`). Until then the secret is not declared and crush runs on the keyless
providers; the deploy app prints which state it is. The module refuses to guess: `clientKeyArmed` reads both files.

To arm a new installation (a new installation mints a new host key):

```bash
ssh root@<laptop> 'cat /etc/ssh/ssh_host_ed25519_key.pub' | ssh-to-age      # on this host: the recipient
```

Put it at `&broadwell` in `.sops.yaml`, then `sops updatekeys platforms/nixos/secrets/ai-meter-broadwell.yaml`.
To rotate the key: `sops edit` that file, a new value for `client_key`, then deploy evo-x2 and broadwell. To cut the
laptop off: remove the client on evo-x2 and deploy; the key it holds is worth nothing from then on.

## The AI route

- **The contract** is one file, `platforms/common/ai-meter-api.nix`: the subdomain, the URL, the health path and the
  upstream path. The server module and this host import it; the tests pin the rc lines against it.
- **The door** is `https://ai-meter-api.home.lan`: a LAN-only Caddy vHost on evo-x2 in front of the proxy
  (`services.ai-meter.lanApi.enable`); the proxy keeps its loopback listener. A request from outside the LAN is
  answered 403 before it reaches the proxy. The certificate is the `*.home.lan` leaf the dnsblockd CA signs.
- **Trust:** the CA is parsed at evaluation from `platforms/nixos/system/dns-blocker-config.nix` and goes into the
  system bundle (`security.pki.certificates`), so curl and crush trust the door without a flag.
- **Resolvers:** both dnsblockd nodes, so `broadwell.home.lan` and the door's name resolve with evo-x2 up or down.
- **The route** is in lars' crushrc (`home.nix`): `provider add zai` and `provider add gemini` with
  `--base-url <door>/v1/<upstream>` and the client key, behind a gate that reads the key and the door's health body.
  While the door is closed both providers are disabled: crush shows no provider rather than a failing one. There is no
  fallback to a direct provider key on purpose (owner ruling): evo-x2 down means no AI on this laptop.
- **Observation points**, read-only, for the deploy app, the verify script and the tests: `broadwell.crush.clientKeyArmed`,
  `ageRecipient`, `clientKeyPath`, `aiMeterUrl`, `aiMeterHealthUrl`, and `broadwell.lanAddress`.
- **What a call costs in time:** the small slot is `zai/glm-4.7-flash`, evo-x2's pin (`platforms/nixos/users/home.nix`). Measured
  2026-12-14 through the door with this host's key: 12 to 82 seconds per call on that model (median 40 over ten calls), 3 to
  5 seconds on `zai/glm-5.3-flash`, and every call sent without a thinking field came back with reasoning tokens. Expect
  compaction and `verify --calls` to take their time; the small-slot row in `docs/todo/services.md` holds the question
  whether both pins move.

## The runner

Since 2026-12-16 the laptop is a second Forgejo Actions runner for evo-x2's Forgejo
(`platforms/nixos/broadwell/forgejo-runner.nix`, `broadwell.forgejoRunner.enable = true`). Why: evo-x2 is often
overloaded, and its one runner builds beside the desktop and the agent sessions. Measured on evo-x2's runner from
2026-12-14 13:17 to 2026-12-16 08:42: 81 jobs, about 25.5 hours of job time, in two slots.

| What it takes                                         | What it does not take                                                                                                                         |
| ----------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| one job at a time                                     | a second job while one runs (the Forgejo holds it until a slot is free)                                                                       |
| a job that fits two cores, 8 GB and the numbers below | a job that needs more, or a container runtime (this machine has none)                                                                         |
| a job whose paths are its own                         | a job that writes evo-x2's disks: seven jobs in six workflow files of three repositories write `/mnt/buildcache/...`, which exists there only |

**Who gets a job** (owner ruling of 2026-12-28, "give broadwell prio over evo-x2"). The Forgejo has no priority between
runners and no wildcard label: it hands a job to the first runner whose labels fit, and it is asked, not pushed. So the
laptop takes CI by default through the labels: with `broadwell.forgejoRunner.takeSharedLabels = true` it declares
evo-x2's two labels (`native`, `ubuntu-latest`) beside its own and asks every two seconds where evo-x2's runner asks
every fifteen (live since evo-x2's generation 1098), so an idle laptop gets every job of those labels first. A job that
must stay on evo-x2 says `runs-on: evo-x2`: evo-x2's runner carries that label since the same generation, and this
machine refuses it (an assertion, and `verify`). A heavy job is two to three times slower here: the owner's choice. A
job that names this machine outright says `runs-on: broadwell`, declared in host mode (`broadwell:host`, read as
`broadwell`).

**The switch is off today** (`takeSharedLabels = false`, the default): the laptop takes only `runs-on: broadwell`. With
it off the module refuses evo-x2's labels, the verify script reads that off the facts and the rendered connection, and
the config check pins both. What keeps it off: state under `/mnt/buildcache`, which exists on evo-x2 only, is written
by seven jobs in six workflow files of three repositories (gogenfilter's `quality`, `build-deploy` and `probe`,
artmann-technologies-website's `deploy`, eventcatalog-hub's `build` and `canary`; journal's CI names the path in a
comment only, its caches are the runner's). Those seven jobs get `runs-on: evo-x2` first, in their own repositories;
then the one option flips, the laptop deploys, and one job of each kind is followed through the forge
(docs/todo/services.md).

**Candidates to move** (the 48 hours to 2026-12-16 08:42 on evo-x2's runner: 81 jobs, about 25.5 hours of job time, in
two slots; path-independent as far as their workflow files say, each read once before it moves): dnsblockd (14 jobs,
360 minutes), modloc (4, 110), ai-meter (6, 75), nextd (20, 64), company-master-data (8, 36), quotaboard (1, 17).
eventcatalog-hub (27 jobs, 790 minutes) is the largest share and was not read.

**Registration (done on 2026-12-16).** A runner declares itself once, with a registration token the Forgejo mints.
evo-x2's runner mints its own at every start through a local call that needs the forgejo user there; this laptop
has no such right, so the token came the way a file comes: read on evo-x2 (`/run/forgejo-runner/token`, root's,
written at its runner's start), encrypted with sops for the laptop's age recipient alone
(`platforms/nixos/secrets/forgejo-runner-broadwell.yaml`, a first rule in `.sops.yaml` with `*broadwell` and
nobody else), deployed, and trashed once the runner was registered. Facts measured on the way: on the real forge
(15.0.12) a token minted on 2026-12-15 19:13:32 still registered 24 hours and 32 minutes later; on a stand-in of
the same version (`checks.broadwell-runner`, 2026-12-17) the token table keeps no expiry at all (`id`, `token` of
43 characters, `owner_id`, `repo_id`, `is_active`, `created`, `updated`), one token registered four runners
(`Runner registered successfully.` each time, a new identity in a fresh directory), and minting a second token left
the first valid. A registration token is a standing key to the forge, not a one-time ticket. And sops-nix renders
the value of the one key the secret names (`key = "registration_token"`), the bare token with no line of its own.

The first start wrote the identity, `/var/lib/forgejo-runner/broadwell/.uuid` and `.token`, root's alone (0400),
and the connection the daemon runs on, `connection-config.yaml`, rendered at every start from the store copy with
the pair in place of the placeholders and owned by the runner's dynamic user (0400).
`broadwell.forgejoRunner.registrationArmed` (read-only) says whether a token is declared; it is false again, and
the rule in `.sops.yaml` stays, inert without a file, for the next registration.

**To register again** (a new installation, or a deleted state directory): mint a token on evo-x2 as the forgejo
user (`forgejo actions generate-runner-token`), or read `/run/forgejo-runner/token` right after evo-x2's runner
started; encrypt it for the laptop's recipient from a scratch directory (a `.sops.yaml` in sight refuses a file
that matches none of its rules):

```bash
scratch="$(mktemp -d)"; cd "$scratch"
printf 'registration_token: %s\n' "$token" > registration.yaml
recipient="$(sed -n 's/^ *- &broadwell //p' "$HOME/projects/SystemNix/.sops.yaml")"
sops --encrypt --age "$recipient" registration.yaml > "$HOME/projects/SystemNix/platforms/nixos/secrets/forgejo-runner-broadwell.yaml"
```

then in the tree `git add -f` the file (the directory is gitignored), deploy, read `declared successfully` in the
unit's journal, trash the file and deploy once more. The deploy app's banner says whether a token is declared,
and `verify` says when it has done its work.

**Starts.** The unit is in no boot transaction (`wantedBy = [ ]`): `forgejo-runner-broadwell-ensure.timer` starts
it two minutes after a boot and again every minute whenever it is not running (a token that arrives, or a stop,
is a minute old at most); it restarts by itself 30
seconds after any exit, with a stop timeout of 120 s so a running job gets its minute to drain. A Forgejo that is
down costs one start attempt every 30 seconds. After a boot the runner is up about two minutes later. Enabled
is not registered: with neither an identity nor a token on the machine a start is skipped (the unit's condition),
so such a machine shows no failing unit, and `verify` says so in a line instead of asking for a declaration.

**What a job finds, and what not.** Host mode, as on evo-x2: the job runs as the runner's dynamic user, with nix,
jq, python3, go, git, nodejs, gzip, tar, gcc and curl on PATH, and with `GOMODCACHE`, `GOCACHE` and
`npm_config_cache` under `/var/lib/forgejo-runner-cache` (a setgid directory of the group `forgejo-runner-cache`,
so what a job makes there stays writable after a switch renumbers the dynamic user; trimmed daily at 06:00 to
30 GiB by the shared trim script, which waits while a job runs). Every start removes the job workspaces of the
one before (`/var/lib/forgejo-runner/broadwell/.cache/act`). A job cannot read the identity pair, a registration
token, the SSH host key or anything else under `/run/secrets`. A job can read the rendered connection, which
carries the runner's own token: host mode gives a job the runner's user, here as on evo-x2. So the label is for
the owner's own workflows, not for a repository where third-party code runs untrusted. `hostname` is not on
that PATH (the first job of the VM test died on it, 2026-12-17; `uname -n` is). An untrusted account cannot
name its own substituters: a job takes the machine's two.

**What it costs the laptop.** nix builds one derivation at a time with four threads (`build-max-jobs = 1`,
`cores = 4`, written after the shared lines of `nix.extraOptions`, which carry evo-x2's 4 and 8; the last line
wins). The daily GC keeps 150 GB free (`max-free`), and a store operation that finds less starts an automatic GC
first (on the laptop, with 454 GB free, none does; in the VM test's 1 GB disk, one before every build). The
unit's memory cap is 5 GB with 3 GB of swap, for the jobs'
own processes: a build through nix runs in nix-daemon's cgroup and is bounded by the two numbers above.

**Reading it.** `ssh root@192.168.1.47 journalctl -u forgejo-runner-broadwell.service -f`. A job announces itself
with `task <n> repo is <owner>/<repo>`, its own output lands in the same journal as `[<job>] | ...` lines.
`nix run .#deploy-broadwell -- verify` runs the `runner` section (see [What verify proves](#what-verify-proves)).

## NetBird

The laptop is a peer of the owner's mesh (owner, 2026-12-17: "is the laptop registered in netbird? because it
should"). `platforms/nixos/broadwell/netbird.nix` declares the nixpkgs client `services.netbird.clients.broadwell`
the way `modules/nixos/services/netbird.nix` declares evo-x2's ([net-vpn](net-vpn.md)): port 51820, the interface
`nb-broadwell` (left unmanaged by NetworkManager), the control plane `https://netbird.larsartmann.cloud` in the
client's environment (`NB_MANAGEMENT_URL`: it rides the client's wrapper, a makeWrapper script, and reaches the
daemon at the first `up`; it is not written into a configuration file, which netbird 0.80 and later refuse), the two
switches of a machine that is itself in the LAN the mesh routes to (`DisableClientRoutes`, `DisableDNS` in
`/etc/netbird-broadwell/config.d/50-nixos.json`: the laptop keeps its own route and the LAN's resolvers),
`services.netbird.useRoutingFeatures = "client"`, `checkReversePath = "loose"` (evo-x2's packets arrive with a mesh
address on the cable) and UDP 51820 open.

**Enrollment follows one file.** `broadwell.netbird.armed` is true exactly while
`platforms/nixos/secrets/netbird-broadwell.yaml` exists and carries the age recipient `.sops.yaml` binds to
`&broadwell` (the runner's rule, `sops-recipients.nix`). While it is true the module declares the secret
`netbird_setup_key` (root, 0400) and one more unit, `netbird-broadwell-login.service`: a oneshot that waits up to
100 s for the daemon to say one of `Connected`, `NeedsLogin`, `LoginFailed`, `SessionExpired`, runs `netbird-broadwell
up` unless it is connected, and says "not yet" (exit 75) otherwise. It is wanted by `multi-user.target` and ordered
after it (not, as nixpkgs has it, by the daemon's wants-directory: systemd 261.3 never queued it there, on evo-x2),
so a boot never waits for it; it needs the daemon, ends inactive, is started again on failure after 30 s, has no start
limit, and is bounded by two minutes. It runs again at every deploy (the switch lists it among the units it started)
and whenever the watch below finds the control plane asking for a login; each of those runs is a one-second no-op once
the machine is a peer (the laptop's second run, at the switch of 16:29, began and ended in the same second). Once the
file is gone the login is gone and the daemon keeps its login by itself. The key's value is never on a command line and
never in a journal: the unit loads it as a credential and the daemon reads the file.

**The file stays armed.** The key's file is not trashed after the enrollment, as the runner's token is: it stays, as
evo-x2's own does (`platforms/nixos/secrets/netbird.yaml`). What that buys: a peer the control plane loses (deleted in
the dashboard, a state directory wiped) is enrolled again with nobody at the keyboard, by the login the watch starts
within five minutes of the daemon saying `NeedsLogin`. What it costs: a reusable, never expiring key stays rendered for
root at `/run/secrets/netbird_setup_key`, and in the repository encrypted for `&broadwell` and `&evo-x2`. Root on this
laptop could read the peer's own private key without it; the setup key adds the right to enroll further devices under
the key's auto-groups. To retire it, trash the file and deploy: the login's script and its place in the boot go (nixpkgs'
stub unit file stays, never started), the secret goes, the daemon keeps its login, `verify` keeps failing on a lost
connection, and the watch then puts an alert in the journal instead of enrolling again. That lever is proven by
evaluation (2026-12-18, commit `46ddec35f`, two clean worktrees at that commit, the file trashed in one): the daemon's
unit text, service configuration, environment and derivation are identical on both sides; the login's `ExecStart` and
its `wantedBy` go; the watch's timer is identical and its script differs in the one line `armed=false`. The choice is
the owner's; the default taken on 2026-12-18 is evo-x2's way.

**The watch** (`netbird-broadwell-watch.service`, its timer `netbird-broadwell-watch.timer`) keeps the machine a peer
once the login made it one. Ten minutes after the boot and then every five minutes it asks the daemon (`status --json`)
and reads the stored configuration, as `verify` does:

| The daemon says                               | The machine was                                                              | The watch does                                                                           |
| --------------------------------------------- | ---------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| nothing (no state could be read)              | whatever                                                                     | fails the run and alerts: nothing is counted, the daemon is left alone                   |
| `Connected`                                   | enrolled                                                                     | nothing; a count without a connection ends                                               |
| anything but `Connected`                      | never logged in (the stored configuration names the cloud, or there is none) | nothing: the login unit's work, with its own retries                                     |
| `NeedsLogin`, `LoginFailed`, `SessionExpired` | enrolled, a key armed                                                        | starts the login unit, which is a no-op once the machine is a peer again                 |
| the same                                      | enrolled, no key armed                                                       | an alert in the journal (priority `err`: `journalctl -u netbird-broadwell-watch -p err`) |
| anything else (`Connecting`, ...)             | enrolled                                                                     | counts the run; the third run in a row restarts the daemon, at most once an hour         |

The restart answers the failure evo-x2 had on 2026-10-17: a unit `active/running` for eight hours with the management
stream lost. There is no push alert: this box has no channel to one, and a peer that is off could not send it anyway. An
observer's check from evo-x2 over the mesh (ten lines in `gatus-config.nix`) would page each time the laptop is off.
The first line is the lesson of the watch's first night: a watch that cannot read is no evidence of a lost
connection, so an empty answer fails the run (the unit is `failed` until the next one) and restarts nothing. Each run
writes what it read to `/var/lib/netbird-broadwell/watch/state` and the time of the run to `last-run` beside it.
`verify` reads the timer, the last run's result, the alerts of this boot and that last read: on a connected machine
the watch's last run must have read `Connected` too. The VM test hands the script each line of the table and lets the
unit read the daemon itself once.

**The first night of the watch (2026-12-18).** The script named the client bare, `netbird-broadwell`, and a system
service's PATH is not the system's (it holds coreutils, findutils, grep, sed and systemd): from its unit the watch
found no client, read no state, took the empty answer for a lost connection and restarted the connected daemon on the
third run, then once an hour, from 20:53 to 00:37 (five restarts, about four seconds of mesh each), with a result of
`success` on every run. `verify` at 20:40 passed: it ran before the watch's first run of that boot (ten minutes after
the boot) and asked only the timer, the result and the alerts. The count was noticed at 21:30, in one line read
after the benchmark run (`watch alerts: 1`), and not followed up before the session broke off; the timer was stopped
at 00:47 and the daemon was connected. The fix names the client by its store path, fails a run that reads no state,
bounds one run at 60 s and writes each read to disk. It is proven at four places: the config check (the store path
in the script, the bound), the scenario suite (the four legs of the read and the watchdog's last read; 268 expectations
after the runner's legs of the next night), the VM test (the unit's own read names a state; an empty one fails the
run and restarts nothing) and the machine.

**The night after (2026-12-19).** The first half of the fix reached master at 00:56 and the machine at 00:57:50, in
a deploy of master by another session (generation 10), which started the stopped timer again: from 00:57 the watch
read the daemon connected on every run, and it logged nothing for the rest of the boot. The whole fix was activated
as a `test` at 01:37 and made the boot default at 09:25 (generation 11: commit `86ccaf98c` plus the fix as a patch,
built in a clean worktree while the auto-commit daemon was down, from 00:57 to 01:39; master holds the fix in full
from `b95cdc63f` on). A `switch` at 11:10 from master (`0c5377d6b`, generation 12) replaced it: all four checks green
there, `verify` against the pinned toplevel PASS with 110 `ok` and no `FAIL`, with `--calls` 112.
The timer ran every five minutes from 00:57 through the night: `Connected` in the state file at every read, no
alert, no restart; the daemon has run since 00:37:32.

The first verdict with the new script failed on a line of another section, the runner's: thirty-three errors in its
journal since 01:09, all of evo-x2's own absences (its switch at 01:36, a stall of a minute at 03:44), the last at
03:45:19 and none repeated. A runner that asks the Forgejo every two seconds shows a standing fault by repeating it,
so the check reads its last five minutes and lists the older errors as information; before that rule twenty seconds
of a restarting Forgejo failed every verdict until a reboot.

**How it went (2026-12-18).** The key is the `personal-devices` setup key the provisioner on pbx keeps
(`pbx-artmann/docs/runbooks/netbird-deploy.md`: reusable, never expiring, auto-group `lan-route`; the laptop is a
personal device like the phone). Read from pbx, encrypted into the file above for `&broadwell` and `&evo-x2` (the
rule sits before the generic one in `.sops.yaml`; the `secrets*` pattern of `.gitignore` needs `git add -f`), and
committed. The first deploy (`test`, 15:30, commit `67240799f`) decrypted it on the laptop, started the daemon and
the login, and the login ran five seconds after the daemon's start: `Connected` at 15:30:52, mesh address
`100.112.225.2/16`, name `broadwell.vpn.larsartmann.cloud`, the relay up, evo-x2, pbx, the phone and one more peer
in the list. No unit failed, the resolvers are the LAN's two, and the LAN's subnet is reached by the cable alone.
`verify`'s seventh section, `netbird`, reads all of that on the machine. The `switch` (16:29, commit `8c00252c2`) made
generation 8 the boot default; the laptop was booted that morning (06:47:24) in generation 7, so the client came up
by two switches until the reboot of 20:38:17, the first boot into a NetBird generation (generation 9, commit
`46ddec35f`, the one that adds the watch): the daemon was started at 20:38:53, `multi-user.target` was reached at
20:38:55, the login ran from 20:38:55 to 20:38:57 as the no-op of an enrolled machine, the client was connected with
two peers before its second minute, and the window's ghostty followed at 20:38:59. `verify` against the pinned toplevel
said `PASS` with 109 `ok`, no `FAIL` and 40 lines of information (106, 0 and 37 before the reboot). All four peers read `Idle` at first: the client connects a peer at its first packet. Three pings from the
laptop to evo-x2's and pbx's mesh addresses and three from evo-x2 to `100.112.225.2` were answered (0.4 to 1.6 ms on
the cable), and evo-x2 and pbx read `Connected P2P` from then on; the phone and `scout-g-sysesnp`, never pinged,
stayed `Idle`. At 19:19 the daemon was still connected.

**Three things learned.**

- A daemon without a stored configuration names NetBird's cloud (`api.netbird.io`) as its control plane until the
  first `up` names another: it is the client's default (`profilemanager/config.go`, `DefaultManagementURL`), and the
  daemon tried it once on the laptop (refused: "no peer auth method provided") before the login rewrote the URL. So
  the client is deployed with its key in the same generation, never ahead of it.
- `StartLimitIntervalSec` belongs to `[Unit]`: in `[Service]` systemd 261 ignores it, and the unit kept the default
  10 s until the VM test read `StartLimitIntervalUSec` off the booted guest (the unit is `unitConfig` now).
- `systemd.services` is keyed by a unit's name without its suffix (`netbird-broadwell-login`, not
  `netbird-broadwell-login.service`); the two options of the module carry the suffix, as `systemctl` and the scripts
  want it.

**To enroll the machine again** (a wiped state directory, a peer deleted in the dashboard): read the key from pbx and
encrypt it in one pipeline, from the repository's root, so that the plaintext lands in no file (the first enrollment
kept a copy in a cache directory for a quarter of an hour and in a trash directory for four hours):

```bash
ssh root@pbx.artmann.tech cat /var/lib/netbird-provision/setup-key-personal \
  | { printf 'netbird_setup_key: '; cat; } \
  | sops encrypt --filename-override platforms/nixos/secrets/netbird-broadwell.yaml --input-type yaml --output-type yaml /dev/stdin \
  > platforms/nixos/secrets/netbird-broadwell.yaml
```

The override names the file whose `.sops.yaml` rule applies (checked with a dummy on 2026-12-18: both recipients).
`git add -f` it (the `secrets*` pattern ignores it), commit, deploy. The login does the rest. The file may stay, as it
does now, or be retired after the first `Connected` (see above). What `verify` says meanwhile: `not enrolled yet`
(information) while the stored configuration still names the cloud and no key is armed; a failure once the stored
configuration names the control plane and the daemon is not connected.

## The watchdog

Since 2026-12-29 the laptop is the one machine that notices evo-x2 being gone: everything else that would page about
evo-x2 runs on evo-x2 (`platforms/nixos/broadwell/watchdog.nix`, `broadwell.watchdog.enable = true`). The owner's
wording of 2026-12-28: an off-box watcher that pages Discord when evo-x2 or DNS `.53` stops answering.

`broadwell-watchdog.service` runs once a minute (`broadwell-watchdog.timer`: two minutes after a boot, then every
minute; a switch that creates the timer on a machine that has been up longer starts the first run at once) and asks
four things of the LAN: a ping of evo-x2 (`192.168.1.150`; one packet, two seconds), its SSH port (a TCP connection
closed again without a word), the virtual DNS address (`192.168.1.53`) for `forgejo.home.lan`, and evo-x2's own address
for the same name. A probe that fails is asked once more after a second: a switch that changes the network profile of
the laptop activates it again, and the first run after the switch of 2026-12-29 read ping and ssh fail beside a DNS
that answered (read at 16:43 that day: 124 runs since, that one `pending`, the rest `good`). The retry is live since
generation 18 (2026-12-30 15:16): its eight runs up to 15:22 read seven times `good` with every probe answering
and once `good` with evo-x2's own address silent for the name, the minute evo-x2 switched itself; three probes
decide, the fourth is written down.

The verdicts: `good` when ping, ssh and the DNS answer; otherwise one failure counted per run: `pending` for the first
two, `alert` on the third (the page), `bad` while it stays so inside the half hour, `remind` for the page that is
repeated every 1800 seconds, and `recovered` on the first good run after a page, which pages once more with the
length of the outage. The options are `evoAddress`, `dnsAddress`, `dnsName`, `interval`, `failAfter` (3) and
`remindAfter` (1800). The newest reading is `/var/lib/broadwell-watchdog/last-run` (`at`, `verdict`, `armed`, the
four readings), the count and the times of the pages in `state` beside it (written as `state.new` and renamed, never
half of one). One run is about 100 ms and 6 MB.

**The webhook is a secret this machine may hold**, although it holds no provider key: `platforms/nixos/secrets/broadwell-watchdog.yaml`,
the key `discord_webhook`, the same Discord webhook that the failure toasts, SigNoz's alerting and discordsync use
(`discord_alert_webhook_url` of `signoz.yaml`; copied in one pipeline, no value on a command line or in a file),
encrypted for evo-x2 and broadwell (a rule in `.sops.yaml`, the recipients from `platforms/nixos/broadwell/sops-recipients.nix`).
`broadwell.watchdog.webhookArmed` (read-only) is true while the file exists and names the laptop's recipient: the
secret is declared then and the unit gets it as a credential (`LoadCredential=webhook:<the sops path>`, root 0400
under `/run/secrets/broadwell-watchdog-webhook`; the unit, a dynamic user, reads it through `%d`), and the script
hands the address to curl through its config on stdin, never a command line. Without the file the watchdog probes and
cannot page: its journal says `not armed (this host holds no webhook)` in place of each page.

What it cannot see: itself (a laptop that is off, asleep or off the LAN watches nothing: evo-x2's Gatus check
`broadwell SSH` pages for that, [docs/agents/monitoring.md](../agents/monitoring.md)), and the LAN's internet (a page
needs Discord reachable). Whether a planned reboot of evo-x2 lasts three bad runs, and so pages, is not measured: the
box's last two boots followed a freeze and a power-off of 30 hours. If it pages on a boot, `failAfter` is the number.

To read it: `ssh root@192.168.1.47 journalctl -u broadwell-watchdog.service -n 5`, or `nix run .#deploy-broadwell -- verify`,
whose `watchdog` section reads the timer, the newest run and its four readings beside its own
([What verify proves](#what-verify-proves)). The first run after a switch belongs in the read of that switch.

## A check on the laptop

The third role of 2026-12-28: a calm disk with KVM for checks that evo-x2 defers during a storm.
`nix run .#check-on-broadwell -- <check> [<check> ...]` (`scripts/broadwell-check.sh`) builds checks of this flake
(`checks.x86_64-linux.<name>`, as `nix flake check` would) on the laptop, one transient unit per check, and prints
each verdict here:

1. `nix flake archive --to ssh://root@192.168.1.47 .` copies the flake and the inputs of its lock into the laptop's
   store (nothing is built here); the units evaluate that store path, never a checkout there (a scratch copy loses
   the inputs to the laptop's garbage collection).
2. Each check is a `systemd-run` unit on the laptop named `check-<name>`, under `RuntimeMaxSec` (14400 seconds
   unless `--timeout` says otherwise) and `MemoryMax=6G`, with a garbage-collector root under
   `/nix/var/nix/gcroots/check-on-broadwell/` that the unit removes when it ends, whatever way it ends. A dropped
   ssh does not end it; `--detach` returns at once and says how to follow its log.
3. The door follows each unit here and ends with one line per check; a failed one is read with
   `ssh root@192.168.1.47 journalctl -u check-<name>`.

A name is one check's under `checks.x86_64-linux` (letters, digits, dots, underscores and hyphens; two dots in a row
are refused), so `nix run .#check-on-broadwell -- broadwell-config broadwell-runner` builds two. What it does not do:
judge pressure here or there (a check that outgrows the laptop fails there with the cap in its log, and stays on
evo-x2), run a check that needs evo-x2's GPU or disks, or write anything under `/home`. The first real ones:
`research-index`, 3 min 46 s on 2026-12-29 (`/nix/store/xxlkamb31hakrb6p2m9bbwimd9bijqbn-research-index`), and the
first VM check, `broadwell-boot`, on 2026-12-30 07:06: the laptop built the three derivations that had changed and ran
the guest twice under KVM in 2 min 40 s (2.2 GB at the peak; the certificate chain verified before and after the
reboot, 34 checks each), and the door printed `built on broadwell` after 175 s in all. Five failing runs came before
it, each on one line of the test (the first trap under [Traps](#traps)).

## Checks

| Check                                    | What it proves                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  | Cost                                                                                                                |
| ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------- |
| `checks.x86_64-linux.broadwell-config`   | the module, by evaluation: the address, the profile, the trust bundle, the route, armed and unarmed, the refusals                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               | seconds                                                                                                             |
| `checks.x86_64-linux.broadwell-boot`     | a VM boots the configuration twice: the address before and after reboot, the MAC, the secret, the certificate chain, and the verify script's five sections run in the guest, with four refusals                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 | about 3 minutes, plus whatever the host's memory-emergency guard pauses the build for (its waits outlast one pause) |
| `checks.x86_64-linux.broadwell-runner`   | a VM boots the configuration beside a real Forgejo 15.0.12: the unit is outside the boot transaction and says so without a token; with a token minted the way evo-x2's runner mints its own it registers once and declares the one label; the verify script's `runner` section passes in the guest and refuses a stopped runner; the timer brings the runner back; a job pushed to the forge runs on it (a user that is neither root nor lars; nix, go, node, jq, python3 and gcc answer; a write into the Go cache; no root-only file readable; a build through the nix daemon), and the job that names `native` does not; the trim runs on a real tree; after a reboot the runner is up again with no token on disk; and what a second registration says is printed as a fact | about 8 minutes with KVM                                                                                            |
| `checks.x86_64-linux.broadwell-deploy`   | the deploy script against a scripted machine (`tests/broadwell-deploy-scenarios.sh`): every refusal and what it protects, what it puts on the machine's stdin, its exit codes; real `ssh-to-age` on keys made in the build; the verify script's `runner`, `desktop` and `netbird` sections on stand-ins                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | under a minute                                                                                                      |
| `checks.x86_64-linux.broadwell-netbird`  | a VM boots the configuration with a key armed for a fixture recipient (a mock sops module, and no management server anywhere): multi-user.target is up while the login is still in its first wait; the login's shape; the first attempt gives up, no unit is failed and the next starts; the two switches, the control plane on the client's command, the key for root alone; the verify script's `netbird` section passes in the guest but the one check that needs the control plane; the watchdog's decisions on a daemon's words handed to it as a file, the daemon restarted on the third run without a connection and not again within the hour, the login started when the control plane asks for one                                                                    | about 5 minutes                                                                                                     |
| `checks.x86_64-linux.broadwell-watchdog` | the watchdog script of the installed laptop against commands that answer from files (`tests/broadwell-watchdog-test.sh`): the four readings, the count, the page on the third bad run, the half hour, the recovery page, the webhook read from a file and sent through curl's config, a probe that fails once and is asked again; and `tcp-probe` itself against a listener and a closed port                                                                                                                                                                                                                                                                                                                                                                                   |                                                                                                                     |
| `checks.x86_64-linux.broadwell-check`    | the check door against a scripted ssh and nix (`tests/broadwell-check-scenarios.sh`): the name rule, what is copied and from where, each unit's bounds and roots, each verdict, the refused arguments                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |                                                                                                                     |
| `checks.x86_64-linux.ai-meter-vm`        | the server side: the LAN door's registry entries, a client on another host, the persistent key in the proxy's mirror                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            | minutes                                                                                                             |

The VMs have no host key of the kind sops-nix uses and no GPU: the boot test proves the unarmed host; the runner and
NetBird tests carry the armed shape with a mock sops module and keys that are nobody's. The armed host on real
hardware is what `deploy-broadwell verify --calls` proves.

## Traps

- **`builtins.pathExists hardware`** guards the hardware import: without it every eval of the `vm` profile (and every
  eval before the file is tracked) would fail on a file only the installed profile owns.
- **A new `.nix` file must be `git add`-ed (or `git add -N`-ed) before any eval** (as for kaby): the flake reads
  tracked files only. A file only in the index stays invisible while the auto-commit daemon is stalled.
- **A script fed on stdin (`bash -s`) is read lazily**: a command inside it that reads stdin eats the rest of it, and
  the script ends early with exit 0. `broadwell-verify.sh` moves itself to fd 3 for that reason; keep that guard.
- **Values that cross to another shell are one quoted word each** (`quote` in the deploy script, `lib.escapeShellArg`
  in the test): an unquoted `a;b;` in a sourced facts file ran `b` as a command.
- **The health gate reads the body**, not the status: Caddy answers 200 from its own error pages. The check is
  `{"status":"ok"}`.
- **A certificate for a test is a Nix string in the test file**: `*.pem` is gitignored, so a copied file is not
  tracked; the door's leaf of 2026-12-13 is pinned with `openssl verify -attime` at a time inside its validity.
- **The profile `broadwell-lan` matches no interface** (type ethernet, autoconnect): eth0 in the VM, `eno1` on the
  laptop. The verify script takes the device from the default route instead of naming one.
- **greetd is anchored to `multi-user.target`** because nothing sets `graphical.target` as the default target on this
  host (there is no display-manager service); without the line the compositor never started after the first deploy.
- **The desktop is off in the `vm` profile** (`broadwell.desktop.enable = profile == "system"`), so the boot test
  cannot see it.
- **`--ozone-platform-hint=auto` must stay in `heliumFlags`**: `pkgs/helium-open.nix` finds the live browser by
  exactly that argument.
- **No blanket `allowUnfree`**: the NUR's crush carries the fsl11Mit license, and
  `nixpkgs.config.allowUnfreePredicate` in `systems/broadwell-modules.nix` lets exactly that package through.
- **Brightness keys need no udev rule**: `brightnessctl` sets the backlight through logind; `programs.light` is a
  retired no-op in this nixpkgs.
- **The repo's shared secret module (`modules/nixos/services/sops.nix`) is not imported**: its dnsblockd CA block is
  unguarded, so it would hand this host the CA private key.
- **`crush` as lars needs a directory lars can read, and `crush run` one he can write**: crush 1.0.0 exits on a working
  directory it cannot stat (`Failed to get current working directory`, from root's home), and keeps its project directory,
  `.crush`, where it is started (`mkdir /.crush: permission denied`, from `/`). `as_lars` starts in `/`; the headless run of
  `--calls` starts in a directory of lars' own under `/run/user/1000`, gone at the next boot. Both were answered by the
  laptop on 2026-12-15.
- **curl writes a body to `-o -`, never to a path that names stdout**: into a pipe, curl 8.23.0 fails with error 23
  (`client returned ERROR on write`) and only the HTTP code is left.
- **After `test` on a running machine NetworkManager may hold a profile it made itself** (`Wired connection N`,
  autoconnect priority -999, under `/run`, gone at a reboot): it appears during the restart, before the declared profile is
  active, and verify fails on it. `nmcli connection delete uuid <its uuid>` removes it; the declared profile stays active.
  It did not come back after the reboot.
- **`systemctl restart greetd` does not end the running session**: the session is a PAM scope of its own
  (`session-N.scope`), it survives the unit, and the new greetd starts a second compositor on the same seat (two labwc
  processes in two sessions, seen on 2026-12-15; the reboot ended it). A changed session file is read by the next session:
  log out from labwc's menu, and greetd starts a new one about 30 s later, or reboot.
- **A check that reads other processes' `/proc/<pid>/environ` wraps the read in a group and silences the group**: kernel
  threads have no environment, and `< "$file" 2>/dev/null` fails in the shell before the second redirect takes effect
  (133 error lines on the first run of the keyboard check, none after). The scenario test runs that loop.
- **A 429 from the door whose body names the concurrency limit is evo-x2's full ai-meter**, not this machine: the key was
  accepted and the call was queued under `crush-broadwell`, then dropped at the door's 270 s. Read the queue as lars:
  `curl -sS -H "Authorization: Bearer $(cat /run/secrets/ai-meter-client-key)" https://ai-meter-api.home.lan/v1/stats |
  jq '.upstreams[] | select(.name=="zai") | .gate'` (`waiting` against `inflight` and `limit`).

- **Enabled is not registered.** A unit without a condition starts, fails at its first leg and restarts forever:
  110 failed starts on the laptop on 2026-12-16, between two deploys. `ConditionPathExists` on either file (the
  identity or the token) makes such a start a skip: inactive, not failed. Each entry needs the pipe (`|/path`, a
  trigger: one that applies is enough): plain entries are one AND, and that unit never starts again once the
  token is retired (the VM test found it on 2026-12-17, before the laptop did). The journal's words differ with the
  pipe: `skipped, no trigger condition checks were met`, where a plain condition says `skipped, unmet condition
  check ConditionPathExists=...`.
- **The shared trim script cannot take the root filesystem as its mount.** It cuts the trailing slash off every
  mount (`MOUNT=${MOUNT%/}` turns `/` into an empty word) and wants the root strictly below the mount. With
  `CI_CACHE_MOUNT=/` the first trim died on `is not a mountpoint` (the VM test found it on 2026-12-17; a trim a
  day would have failed on the laptop). The unit names the tree itself as the mount: `ReadWritePaths` binds it
  into the unit's namespace, where it is a mountpoint, and the root is that directory spelled with a trailing
  `/.`.
- **An attribute beside `lib.mkIf` is not read.** `{ ... } // lib.optionalAttrs ...` after an `mkIf` block is a
  module of another kind: the module system takes a condition and a content from it and nothing else. Put it
  inside (the first runner deploy, 2026-12-16).
- **`path` is the service's, not its `serviceConfig`'s.** Inside `serviceConfig` it is a key systemd does not
  know (`Unknown key 'path'`, one line per entry, in the journal of PID 1, not of the unit) and the unit has no
  tools.
- **sops-nix renders the value of the one key a secret names**: the bare value, no line of its own. A reader that
  wants `key: value` finds nothing. This sops-nix names an owner as numbers (`uid`, `gid`; 0 unless given), not as
  `root`.
- **systemd sets a unit's mount namespace up before its first `Exec` line, root legs included**: a
  `ReadWritePaths` entry that does not exist yet fails the unit at `NAMESPACE`. The cache tree is declared with a
  `systemd.tmpfiles.rules` line, not made by a root leg.
- **The number of a dynamic user changes with every switch** (evo-x2, 2026-11-08): a file of the unit's user from
  an earlier start may belong to nobody. The identity pair is root's alone, the legs that touch it are root's, and
  every start removes the job workspaces of the one before.
- **A dynamic user's state directory is a symlink** (`/var/lib/forgejo-runner/<name>` to `/var/lib/private/...`):
  `stat` without `-L` answers the link's owner.
- **A test VM runs the NixOS firewall.** A stand-in forge on another VM is not reached until its port is admitted,
  and the runner's call is then dropped, not refused (`deadline_exceeded`).
- **nixos-rebuild evaluates on this host and builds on the build host**: it copies the derivation's closure, not
  the flake's inputs. `nix flake archive` goes first (the deploy app does it).
- **`sops --encrypt` refuses a file that matches no rule of a `.sops.yaml` in sight** (`no matching creation
  rules found`), `--age` given or not. Encrypt from a directory without one.
- **`\:` in a POSIX regex is undefined** (GNU grep warns): a bracket `[:]` is right. **`${!var%%:*}` is no
  indirect expansion**: name the variable first, then `"${!variable}"`.
- **A new secret needs `git add -f`, and an untracked one is invisible to the flake**: `.gitignore`'s `secrets*`
  matches every file in `platforms/nixos/secrets/`. The NetBird key sat in the tree untracked while the arming rule
  read "not armed": `builtins.pathExists` is false for a file the flake does not see.
- **`sops = lib.optionalAttrs ...` inside an `mkIf` block is "The option 'sops' does not exist"**: a condition on the
  module list (`options ? sops`) may name an attribute only at the top level, beside the `mkIf` (as `default.nix` and
  `forgejo-runner.nix` do it); a condition on the configuration (`cfg.armed`) goes one level down, into the value.
- **nixpkgs writes a stub `<client>-login` unit for every client** (it carries the debug bundle's environment):
  `systemctl show -p ExecStart --value` is empty for the stub; what a login has is its `ExecStart`.
- **A oneshot without `RemainAfterExit` logs `Starting`, never `Started`**: count its `Starting` lines to count its
  runs.
- **A daemon that was never logged in dials `api.netbird.io`** (the client's default) until the first `up` names
  another: `PermissionDenied ... no peer auth method provided` in its journal is that, not a fault.
- **The daemon unit's `Environment` does not carry `NB_MANAGEMENT_URL`**: the client's wrapper does (a makeWrapper
  script, `--set-default`); read `ExecStart`'s `path=` and that file.
- **A WireGuard interface that is up reports operstate `unknown`**, not `up`: the first `verify` after the enrollment
  failed a healthy machine on that word.
- **jq's `a // b` reads `false` as missing**, and `${!#}` is the unit in `systemctl show -p ... <unit>`.
- **`evaluated {...}` already returns `.config`** (the deploy app's evaluation): one more `.config` is a type error.
- **A `case` pattern is anchored at both ends**: `*watch.service` does not match `-u watch.service -b`; a stand-in
  that is to answer a `journalctl` call needs `*watch.service*` (the scenario suite said "not shown" on 2026-12-18).
- **In a Nix `''` string an empty word in a bash `case` (`in '' | ...`) ends the string**: `[[ $x =~ ^[0-9]+$ ]]`
  needs no quote pair.
- **Every commit makes a new toplevel**: `system.configurationRevision` is the commit hash, and nixpkgs puts it into
  the reload and restart triggers of `polkit.service` and `dbus-broker.service`, into `/etc/dbus-1` and the fish
  completions. A switch after a commit that changed a document builds 15 derivations (2026-12-18), reloads the two,
  and starts the login unit again under "new units".
- **A peer is `Idle` until the first packet reaches it**: four `Idle` peers at the first `status` is a freshly
  connected client, not a fault.
- **A trashed file of `~/.cache` goes to `~/.cache/.Trash-1000/`**: the cache filesystem has a trash of its own, and
  `trash list`, which reads `~/.local/share/Trash`, does not show it. `trash-rm <name>` removes it there too.
- **A system service's PATH is not the system's**: it holds coreutils, findutils, grep, sed and systemd, not
  `/run/current-system/sw/bin`. Name every binary a script of a unit runs by its store path (`lib.getExe`), as the
  login does. The first watch named the client bare, read no state on 45 runs and restarted a connected daemon once
  an hour for four hours, with a result of `success` (2026-12-18).
- **A test that hands a script its input proves the logic, not the script's own read**: the VM test passed seven
  times with the watch's status handed over as a file while the watch's real read was broken. Let the test run the
  real read once and refuse an empty answer.
- **`verify` right after a boot has not seen the watch run** (its first run is ten minutes after the boot), and a
  unit's `Result` says nothing about what a script decided: read the watch's state file and its journal after a run.
  A line read in passing and not followed up (`watch alerts: 1`, 21:30) cost three more restarts.
- **An error in a journal is not the machine's state**: a poller writes an error for as long as the other end is
  away and nothing when it answers again. Read a poller's errors by their age (the runner's: its last five minutes),
  and list the older ones. The old rule, any error since the runner's last declaration, failed a healthy laptop for
  eight hours after twenty seconds of a restarting Forgejo (2026-12-19).
- **A VM test cannot read a file of the driver's store closure by its store path** (five runs of five through the door,
  2026-12-30 01:19 to 02:40, each at the test's `openssl verify`; evo-x2 four runs in a row on 2026-12-19 and none
  since). The guest's `/nix/store` is an overlay over the host store's share (`/nix/.ro-store`, virtiofs), and on the
  laptop that overlay listed 894 of the share's 939 entries at one boot and 900 at another of the same build (45 and
  39 left out, 37 of them the same: mostly what the guest's own system does not contain, among them the test script,
  the driver, the python packages it reads and the certificate the boot test verifies, but ten of the 39 are in
  broadwell's system closure, so the line is not the system's closure); the certificate and the twelve others probed
  were readable through `/nix/.ro-store` and `No such file or directory` through `/nix/store`. The cause is not
  established (the upper layer is an empty tmpfs and the lower the share; the guest kernel is the test's own on both
  hosts). A first reading that day said none of the hidden entries was in the system's closure: that came from a
  compare of two lists that differed by a trailing blank, so a compare gets one name known to be on both sides first. The driver hands such a file over, `machine.copy_from_host` through the
  shared directory `/tmp/xchg`, as `tests/test-broadwell-boot.nix` does for the certificate and the verify script since
  2026-12-30. The same error on evo-x2 is still rerun once before it is read as a change.

## Open items

- The real lid movement is not seen yet (see [Desktop](#desktop)).
- `verify --calls` depends on z.ai having a slot on evo-x2: its first run of 2026-12-15 (08:23) was dropped after the door's
  270 s with 51 calls waiting, its second (13:01) was served. Read the queue before a run ([Traps](#traps)).
- The laptop runs generation 18 since 2026-12-30 15:16 (master at `3d0cb8f4a`, deployed from a clean worktree after its
  four cheap checks passed through the check door: the watchdog's retry, the runner's checkout credentials (its uuid and
  token as two files of the runner's, `verify` reads them), kernel 6.18.71 installed; generation 17 of 2026-12-29 14:38
  (`b71e1cb50`) had brought the armed watchdog, the nix daemon's caps and the runner's shared-label option off, and
  generation 13 of 2026-12-20 `hwid` and the time client's units), switched, not booted: the running boot is still the
  one of 2026-12-18 20:38 into generation 9 (kernel 6.18.68), and a boot into 18 is not seen yet (the window is proven
  at two boots into 7 and 9, and the boot test boots the configuration of 18 twice under KVM on the laptop itself,
  34 checks each, 2026-12-30 07:06). The boot entry of 18 is the loader's default (read 15:24). `verify` passed on it
  at 15:22 (`VERIFY PASS`, 20 s). What the main tree gained after `3d0cb8f4a` reaches it with the next deploy.
- The NetBird key's file stays armed: whether it is retired is the owner's call ([NetBird](#netbird)).
- The watchdog's first real page is not sent yet: its paging is proven by the scenario suite, with a recorded curl
  ([The watchdog](#the-watchdog)). The first outage, or reboot, of evo-x2 is the proof still open.
- No push alert when the laptop leaves the mesh: the watch heals and writes its journal. An observer's check from
  evo-x2 over the mesh would page each time the laptop is off.
- The laptop takes only `runs-on: broadwell` today: `takeSharedLabels` is off until the seven jobs that
  write evo-x2's build cache say `runs-on: evo-x2` (their repositories are the owner's to push), then one option flips
  ([The runner](#the-runner)). The first real job ran on it on 2026-12-29, the check `research-index` through the check
  door; the first CI job is still open.
- The evaluation of a deploy runs on evo-x2 (about a minute per step); the app could evaluate on the build host.
- The registration token of 2026-12-15 19:13 is, by everything measured, still valid at the real forge: on a
  stand-in of the same version a token never expires, registers any number of runners, and minting another leaves
  it valid ([The runner](#the-runner)). Deleting it in the forge's administration is the owner's hand; whether
  15.0.12 offers that was not looked at.
- The static address, the client key and the AI route are live since generation 2 (2026-12-15 08:08) and verified after the
  reboot.
- `192.168.1.151`, the DNS backup node, still answered `broadwell.home.lan` with evo-x2's address on 2026-12-13 (a
  generation behind; not this host's to deploy).
- No armed VM test for the laptop's own key: the VM tests carry a mock sops module and keys that are nobody's; the
  real render is proven on the machine (`verify`, and `verify --calls` for the client key).
- No monitoring of the laptop beyond the NetBird watch, the runner's own restarts and evo-x2's Gatus check
  `broadwell SSH` (live since evo-x2's generation 1099, 2026-12-29 18:06); no offsite inclusion.
- The labwc desktop is a second copy of `platforms/nixos/rpi3/desktop.nix` (candidate for one shared module).
- No battery warning in the session (labwc has no bar).
- TLP or power-profiles not configured.
- The CMOS coin cell is probably dead (clock was five years off at boot; NTP fixes the clock after every boot).
  The box lists the LAN time server `192.168.1.151` before the public pool since generation 13
  ([time-server.md](./time-server.md); read on 18, 2026-12-30 15:30: `Server: 192.168.1.151`, leap normal), and its
  re-anchor timer runs there since generation 18; a Pi without time answers `stratum 0` and is skipped.
