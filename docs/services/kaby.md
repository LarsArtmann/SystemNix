# kaby: retired gaming PC as a home server (runbook)

**Host config:** `systems/kaby.nix` (host assembly) + `systems/kaby-modules.nix` (the module list per profile: `system` is the installed machine, `iso` the install image, `vm` the installed machine without its disks, for the VM test) + `platforms/nixos/kaby/default.nix` (the server config; options `kaby.staticAddress.enable`, `kaby.crush.enable`, `kaby.desktop.enable`, `kaby.ai.enable`, and the read-only `kaby.lanAddress` and `kaby.crush.providerKeysArmed`) + `platforms/nixos/kaby/home.nix` (`lars`' Home Manager home: the crush set) + `platforms/nixos/kaby/hardware.nix` (labelled disk geometry and the boot loader)
**Apps:** `nix run .#kaby-iso` → `result-kaby-iso` (`nixosConfigurations.kaby-iso.config.system.build.isoImage`); `nix run .#deploy-kaby` (`scripts/kaby-deploy.sh`)
**Checks:** `checks.x86_64-linux.kaby-config` (pure evaluation, `tests/test-kaby-config.nix`) and `checks.x86_64-linux.kaby-network` (VM, `tests/test-kaby-network.nix`)
**Created:** 2026-12-09. Installed onto its disk from evo-x2 on 2026-12-16 ("Install from evo-x2" below); never booted on the hardware yet. Since 2026-12-11 the installed profile carries the static address and the crush set; what is proven about it is under "Tests".

## Role

The house's second x86 box, replacing nothing: an Intel i7-7700K (Kaby Lake, 4 cores / 8 threads), 32 GB DDR4-2400, a
GeForce GTX 1080 (GP104, 8 GB). The owner's ruling of 2026-12-11 makes the 2 TB NVMe that was the Extra1 disk its boot
and root drive. The disk was rescued on 2026-12-15 (the owner renamed the three unreadable entries on the Mac, and the copy tool's rerun found every entry, 459,672 of 459,672) and wiped on 2026-12-16, after the owner ruled that those three were the entries they cared about, so the 16 remaining all-zero files went with it (the plan:
`docs/planning/2026-12-10_02-55_SUPERB-extra1-backup-completion-and-kaby-first-class-host.md`). It is a quiet server
with an optional desktop:

| Posture          | Option                       | What runs                                                                                                                                                                                                       |
| ---------------- | ---------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| server (default) | none                         | sshd, NetworkManager with the static profile `kaby-lan`, avahi, zram, the crush set for `lars` (a Home Manager home, the NUR crush build, the daily provider-catalog update); no display manager, no GPU driver |
| desktop          | `kaby.desktop.enable = true` | greetd + tuigreet, niri, pipewire, xdg-desktop-portal-gtk, the NVIDIA driver, `foot`, xwayland-satellite                                                                                                        |
| AI               | `kaby.ai.enable = true`      | `llama-kaby.service`: llama.cpp's `llama-server`, OpenAI-compatible, CPU only, port `ports.llama-kaby` (8852), firewall-opened on the LAN                                                                       |

Deliberately absent: the evo-x2 service catalogue, the `modules/nixos/services/*` auto-discovery, DankMaterialShell, Steam,
any monitoring (evo-x2 scrapes nothing here yet), and the repo's shared sops module (`modules/nixos/services/sops.nix`):
its dnsblockd CA block is not guarded by the gateway option, so importing it here would hand this host the CA private
key. kaby declares its own `sops.age.sshKeyPaths` instead. The box has to be debuggable at a desk three rooms away, so
it carries nothing it does not need.

**The desktop posture needs a password.** greetd authenticates through PAM/tuigreet, so a key-only account cannot log in
graphically: run `passwd lars` on the box (or `nixos-enter --root /mnt -c 'passwd lars'` during the install) BEFORE
flipping `kaby.desktop.enable`. SSH stays key-only either way, and the password is never stored in this repo.

## Identity facts

- **Name:** `kaby`. `kaby.home.lan` is `hostRecords.kaby` in `platforms/common/dns-local.nix` (192.168.1.152), and that
  record is the single source: the interface takes its address from it (`kaby.lanAddress`), and both dnsblockd nodes
  serve it once they run a generation that carries it. A name without a host record resolves through the `*.home.lan`
  wildcard to evo-x2, which is why the record was written before the machine exists. **`kaby.local`** (avahi/mDNS,
  `services.avahi.nssmdns4`) is true by construction and needs no resolver.
- **Network:** NetworkManager owns the interface in every posture (`networking.useDHCP` must stay false while NM owns
  it). The installed system sets `kaby.staticAddress.enable`: ONE keyfile profile, `kaby-lan` (ethernet, autoconnect,
  not pinned to an interface name, `method = manual`, `address1 = <kaby.lanAddress>/<prefix>,<gateway>`, and both
  dnsblockd nodes as resolvers from `networking.local`, the virtual address first), `settings.main.no-auto-default =
  "*"`, and an explicit `nmcli connection up kaby-lan` after `NetworkManager-ensure-profiles`. The install image stays on
  DHCP: the installer must come up on any network.
- **Why the static profile is shaped this way** (found 2026-12-10, before any hardware existed): `ensureProfiles`
  writes its keyfile and reloads only AFTER NetworkManager is up, and NetworkManager makes its own DHCP profile ("Wired
  connection N") for the first ethernet device it sees. Whichever is first at boot decided on which address the box
  answers. `no-auto-default` removes the competitor and the explicit activation removes the race; only a booting machine
  proves it, which is what the VM test does.
- **Users:** `lars` (uid 1000, `wheel`, fish) and `root` (bash), both key-only (`hashedPassword = "!"`, the two keys
  rpi3-dns also authorises). `mutableUsers = false`, `security.sudo.wheelNeedsPassword = false`. Set a password on the
  box with `passwd` if a password login is ever wanted — that is a local act, not a repo secret.
- **Swap:** zram only (`memoryPercent = 50`, zstd), no disk swap.
- **ZFS:** disabled (`boot.supportedFilesystems.zfs = mkForce false`).

## Install (one boot from the image)

The image carries two things for the install: this flake at `/etc/kaby-flake`, and the INSTALLED system with its whole
closure, named in `/etc/kaby-system`. Installing therefore needs neither a network, nor a key, nor a compiler.

**Do not install with `nixos-install --flake /etc/kaby-flake#kaby`.** That was the documented command until 2026-12-11,
when the image carried only the flake. Evaluating this flake reads dozens of inputs of its lock, among them more than a
dozen owner repos locked over SSH (a clean-store evaluation on evo-x2 fetched 15 of them, with this machine's key), and
the owner packages are on no binary cache: on a box without a key that command fails before it installs anything.
`tests/test-kaby-config.nix` pins that the image carries the installed system and the pointer file.

1. Build the image on evo-x2: `nix run .#kaby-iso` (`result-kaby-iso/iso/nixos-kaby.iso`; 1.58 GiB before the installed
   system went onto the medium). Build it shortly before the install: the system on the medium is what gets installed.
2. Write it to a USB stick (any writer; `dd if=<iso> of=/dev/sdX bs=4M status=progress oflag=sync`), boot the old PC from
   it (UEFI, CSM off).
3. Partition and label. The installed config mounts **labels, not UUIDs** (see `hardware.nix` for why), so the two
   labels ARE the contract:

   ```bash
   # UEFI: 1 GiB ESP, remainder btrfs root. Adjust /dev/nvme0n1 or /dev/sda to the box.
   parted -s /dev/nvme0n1 mklabel gpt \
     mkpart ESP fat32 1MiB 1025MiB set 1 esp on \
     mkpart root btrfs 1025MiB 100%
   mkfs.fat -F 32 -n kaby-esp /dev/nvme0n1p1
   mkfs.btrfs -L nixos-kaby /dev/nvme0n1p2
   ```

4. Mount and install:

   ```bash
   mount /dev/disk/by-label/nixos-kaby /mnt
   mkdir -p /mnt/boot
   mount /dev/disk/by-label/kaby-esp /mnt/boot
   nixos-install --system "$(cat /etc/kaby-system)" --no-root-password
   ```

   `--no-root-password` is correct here: root is key-only. Give `lars` a password before rebooting if a console login is
   wanted: `nixos-enter --root /mnt -c 'passwd lars'`.
5. Reboot. Unlike the image, the installed system comes up on the static address (`kaby.lanAddress`, 192.168.1.152)
   and answers `kaby.local`. Prove the first boot from evo-x2: `ssh root@192.168.1.152 readlink /run/current-system`
   equals `nix eval --raw .#nixosConfigurations.kaby.config.system.build.toplevel`, `ssh lars@…` works with the same
   key, and `dig +short kaby.home.lan @192.168.1.53` and `@192.168.1.151` both answer 192.168.1.152 (each resolver
   does so from the deploy that gave it the record).
6. Register the host for its secrets: "Provider keys" below.

**Legacy/CSM boot:** `hardware.nix` uses systemd-boot, which needs UEFI. A box set to legacy boot needs
`boot.loader.grub` instead — swap the loader there, do not fight the firmware.

## Install from evo-x2 (the path taken on 2026-12-16)

The disk sits in a USB enclosure on evo-x2, so the system was installed onto it there and not from the image at the box.
Nothing of this ran on the box: the first boot is still the first proof. The scratch scripts of that morning are
`kaby-disk-prep2.sh` and `kaby-install.sh` under `~/.cache/kaby/`, with their logs.

1. **Prepare the disk**, as root in a transient unit, after guards on model (`CT2000P3PSSD8`) and serial: `wipefs
   --all`, then the two partitions and labels of the contract above with `parted` (`mklabel gpt`, `mkpart ESP fat32
   1MiB 1025MiB set 1 esp on`, `mkpart root btrfs 1025MiB 100%`), `mkfs.fat -F 32 -n kaby-esp`, `mkfs.btrfs -L
   nixos-kaby`, the root mounted at `/mnt/kaby`. The enclosure passes no TRIM (`DISC-MAX` 0 B), so this is a reformat,
   not a flash-level erase.
2. **Copy the model** onto the root, `/var/lib/llama/models/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M/`: five files,
   44,551,897,701 bytes, each proven by the sha256 of the bytes read from `/data` against the sha256 of the bytes on the
   disk (shard 1 `a4effbc4…b7d27`, shard 2 `93667399…c2f25e`, mmproj `2cbab983…f1855`). The owner asked for the model
   on the disk on 2026-12-16. It is data there: the model kaby serves is the one under "AI inference".
3. **Build the toplevel with one override**: `boot.loader.efi.canTouchEfiVariables = lib.mkForce false`, through
   `extendModules` on `nixosConfigurations.kaby` and a one-module file outside the tree. The reason follows below.
4. **Install**: ESP mounted at `/mnt/kaby/boot`, then `nixos-install --system <toplevel> --root /mnt/kaby
   --no-root-password --no-channel-copy` (closure 2.6 GB, 815 store paths, 47 seconds).
5. **Prove on the disk**: `sgdisk -v` finds no problem; `/boot/loader/entries/nixos-….conf` is generation 1 with
   `root=fstab`; systemd-boot 262.2 lies at `EFI/systemd/systemd-bootx64.efi` and at the fallback
   `EFI/BOOT/BOOTX64.EFI`; `/nix/var/nix/profiles/system` is the toplevel. Then unmount, `rmdir /mnt/kaby`,
   `udisksctl power-off -b /dev/sde`.

**The first-boot proof of this disk differs from step 5 of the image path:** `ssh root@192.168.1.152 readlink
/run/current-system` must print `/nix/store/1yn7sdp83i61wmgicinmnmf9lx8bycdq-nixos-system-kaby-27.05.20261209.a349d4b`.
That is not the toplevel `nix eval --raw .#nixosConfigurations.kaby.config.system.build.toplevel` prints, because the
override changes the derivation, so the equality of the image path holds again only after the first `deploy-kaby`.

**One gap in the generation on the disk:** its initrd has 59 module files and no `uas.ko` (read from the archive itself),
while the enclosure on evo-x2 attaches as `uas` (`scsi host1: uas` in the kernel log). So generation 1 boots the disk
from an M.2 slot (`nvme`) or on SATA (`ahci`), and from a USB enclosure only if the kernel drives that bridge with
`usb-storage`. `uas` is in `hardware.nix` since 2026-12-16: the next generation's initrd carries it (60 module files,
proven by a build), and it reaches the disk with the first `deploy-kaby`.

**Why the override belongs in every install that runs on another machine:** `nixos-enter` binds `/sys` into its chroot
RECURSIVELY, so bootctl inside can reach the EFI variables of the machine that runs the installer. With the option at
its default, `true`, `bootctl install` can write a boot entry for the USB disk into evo-x2's firmware and put it
first in the boot order. That is read from the builder and from `nixos-enter`, never run: the test would have put a
foreign entry into evo-x2's firmware. bootctl printed that it runs in a chroot and turns on `--graceful`, and its help
says that flag only keeps a failed variable write from being fatal, so a chroot run is not proven to stay away from the
variables either. With `false` the builder passes `--variables=no`, and kaby reaches the loader through the
fallback path, which needs no boot entry. evo-x2's `BootOrder` and `Boot000C` read the same before and after (sha256 of
the two efivars files). bootctl noticed the chroot by itself ("Running in a chroot, enabling --graceful"); that line was
not relied on. Later generations, built on kaby from the normal configuration, run `bootctl update` there with the
option true and add the entry to kaby's own firmware.

**Measured on the way, on a box under an IO storm (io PSI 69 to 84 %, load 80 to 130):**

- `sgdisk --zap-all` ends in a global `sync()`, and that sat for more than 20 minutes in `wb_wait_for_completion` after
  its four writes were done. `wipefs` is enough before `parted mklabel`; a tool that calls `sync()` is not a tool for a
  storm (the eject watcher of 2026-12-15 hung the same way).
- The model read from `/data` ran at 2 to 23 MB/s and stalled in `blk_mq_get_tag`: the root NVMe queue has 256 requests
  of 128 KB, and the storm holds the slots. Three levers, each measured: `io.weight 1000` on the unit's cgroup took one
  stretch from 23 to 70 MB/s; `read_ahead_kb` 8192 on `nvme0n1` (was 128) changed nothing measurable and was set back;
  `ionice -c 1` on the reader took the second shard from 6 to 36 and then 89 MB/s. Shard 1 took 28 minutes, shard 2 six.
- The ESP was mounted without `fmask=0077,dmask=0077` during the install, so bootctl warned about a world-accessible
  random seed file; the installed system mounts it with those options.
- Two slips cost minutes, not data: a retyped store path without its dash failed the script's own guard before anything
  was written, and the first `nix build --expr` left `.config.system.build.toplevel` off and built nothing.

## First boot: the box shows no display (2026-12-16)

The NVMe went into an M.2 slot, the box was powered on with a cable to evo-x2's switch, and the monitor stayed dark.
Everything below was read from evo-x2, without the box. Each line says what it rules out.

The box had run Windows 10 until that swap (owner, 2026-12-17), so the swap is the trigger: the drive, or what had
to be touched to reach the slot, which lies under the card. The old SSD, a Samsung 1 TB with that Windows, is in use elsewhere and the owner wants no Windows on this box
(owner, 2026-12-17), so it is not a test part and the `00` list below stands on its own. Before the swap
the CPU ran at 100 degrees in games (owner), which does not explain a `00` (an overheating CPU throttles or the box
shuts down) and has to be fixed before the box runs all day: the pump block on the CPU is the first suspect.

**The box is not on the LAN at any level (15:00 to 15:05, and again at 17:20).** The installed profile sets 192.168.1.152 through the
`kaby-lan` profile, runs avahi and answers SSH, so a userspace with its interface up would show in three ways. It shows
in none:

- ARP: `192.168.1.152` stays `00:00:00:00:00:00` with flags `0x0` in `/proc/net/arp` (an entry nobody answered), and
  `ping` to it loses every packet, while the router (`.1`), rpi3-dns (`.151`) and broadwell (`.47`) answer in the same
  command.
- A TCP connect to port 22 of all 254 addresses, then `/proc/net/arp`: 11 distinct devices with a MAC, every one known
  (the router and one more device of its vendor prefix, two MacBooks, four devices with a random MAC, broadwell,
  rpi3-dns, the Shelly). A wired NIC on a desktop board has a vendor MAC; none is unknown.
- Name discovery: mDNS for `kaby.local` is answered by the two MacBooks only (`kaby.local` through DNS is the block
  IP, `.local` is a blocked name there), and the IPv6 all-nodes ping finds evo-x2 itself, the Pi and the random-MAC
  devices, no other wired host.

So either the box does not start (nothing on screen, nothing on the wire), or it starts and stops before
NetworkManager brings the interface up (loader, kernel, stage 1). A box that reached userspace would answer.

**192.168.1.150 is evo-x2's own address on eno1.** A ping answer, an SSH banner or an mDNS line with that source is
evo-x2 answering itself. A multicast query sent from evo-x2 returns to its own socket as an echo, with that source
address and the queried name in the packet: on 2026-12-16 at 16:31 three such lines named `kaby` and cost 40 minutes,
until a successful ping that left no ARP entry and a capture on rpi3-dns (`arping`, `tcpdump`) showed that evo-x2 alone
answers for the address. A probe drops the packets of its own addresses, and a second vantage point settles who owns
an address. The sweep at 17:20, with that echo excluded, read like the one at 15:05.

**What is proven about the disk's content, from the store copy of generation 1:**

- The initrd carries `nvme`, `ahci`, `libahci`, `sd_mod`, `usb-storage`, `xhci-pci`, `ehci-pci` and `btrfs` (59 module
  files, read from the archive behind `1yn7sdp83i61wmgicinmnmf9lx8bycdq-nixos-system-kaby-…/initrd`), so the M.2 root
  is in its reach. Only `uas` is missing (above).
- The kernel command line is `root=fstab loglevel=4 lsm=landlock,yama,bpf`: no `console=` and no `quiet`, so a working
  display gets the loader menu, then the kernel's messages, then `kaby login:`.
- The partition table and the ESP were read on the disk before it left (step 5 above): the ESP with its type and the
  fallback loader, the entry file, the system profile.

**Read the box by what it shows, in this order. Each sign has one meaning:**

1. **The board's debug LED shows `A2` and keeps it (the owner's sign of 2026-12-16, 19:00).** `A2` is AMI's "IDE
   Detect", the stage at which the firmware looks for drives. It comes after memory training, after the video and
   console initialisation and after USB, so CPU, memory and graphics passed and nothing on the disk has run. Power off
   fully and on again once (cold boots that hang at `A2` and start on the second try are reported); reseat the M.2
   drive and its screw; unplug every other drive and every USB device; then clear CMOS (the button on the rear panel
   of this board, or the jumper JBAT1), which is the vendor's documented step for `A0` and `A2`. The LED keeps the
   last code, so `A2` beside a running system means nothing; beside a dark monitor it is a drive that is not found or
   does not answer, and the display cable is a second suspect (DisplayPort against HDMI is a reported pair).
2. **The debug LED shows `00` and keeps it (the owner's second sign, 2026-12-17, fans spinning).** `00` is not a code:
   MSI's table for the Z270 Gaming M7 lists it only as the CPU temperature after a full boot, and AMI's first checkpoint
   is `01`. So no code was emitted since reset and the CPU is not running the firmware. In this order: the GAME BOOST
   knob at the bottom corner of the board, under the power and reset buttons, to `0` with the power off (the manual:
   "CPU - indicates CPU is not detected or fail" is the LED the owner found lit beside the `00`; any knob position other
   than `0` applies an overclock at every power on, `0` is straight up and stage 11, 5.2 GHz for the i7-7700K, is its
   left neighbour; the red LED beside it, lit in the photos of 2026-12-17, means the knob and not the BIOS is in charge,
   and a reset does not change the knob); then power off, power supply off, hold the power button for ten seconds, and
   press the 8-pin CPU power plug (`CPU_PWR1`, top left of the board) firm at both ends; the Clear CMOS button on the rear panel (power off, hold 5 to 10 seconds; on MSI's forum for
   this board and code two users traced `00` to Fast Boot and to the XMP memory profile); two memory sticks only,
   `DIMMB2` first and then `DIMMA2` (the manual's rule), every USB device unplugged, the card and both power plugs
   reseated; BIOS FLASHBACK+ with the newest BIOS (`7A57v17`) renamed `MSI.ROM` on a FAT32 stick in the rear port
   marked for it, which needs nothing but the two power plugs; then one memory stick, no card, the monitor on the
   board's HDMI or DisplayPort; then open the cooler block and look at the CPU and the socket. `00` with the CPU LED
   in that state is the CPU, the board or the PSU. Neither the thermal paste nor the drive is a step before that: paste
   matters only once the CPU runs (it is the 100 degrees to fix afterwards), and the firmware has not looked at any
   drive when the CPU LED is lit.
3. **No splash at power-on, no white text, the monitor says no signal.** Nothing on the disk has run. This is the
   board, the card or the cable. On this board the flat slot `M2_1` lies right above the first x16 slot, under the
   card, so after that install the card is the first suspect: reseat it and its power cables, then try the board's
   own video output with another cable or input, and read the EZ Debug LEDs beside the digits (CPU, DRAM, VGA, BOOT).
4. **The splash shows.** Press the setup key (DEL or F2 on most boards). The board must boot UEFI, not CSM: a legacy
   boot cannot load systemd-boot (the comment at the top of `platforms/nixos/kaby/hardware.nix`). In the boot menu the
   disk appears as `UEFI: CT2000P3PSSD8…`: the firmware finds `\EFI\BOOT\BOOTX64.EFI` without a boot entry, which is how
   the disk was installed. Pick it.
5. **The `Nixos` menu of systemd-boot shows and Linux stops.** A photo of the last line is the evidence; stage 1 names
   a missing device or module on its own.
6. **`kaby login:` shows.** The box is up. It answers on the LAN within a minute, and the first-boot proof above runs
   over SSH. A prompt with a silent LAN points at the interface (cable, `enp` name, the `kaby-lan` profile), and the
   deploy wrapper's probes name it.

Sources for `A2`: ASUS FAQ 1043948 ("boot up device abnormal": reconnect the SATA cables, reseat the M.2 drive and its
screw, try another cable, port or drive, clear CMOS), AMI's checkpoint list, MSI's debug code table; the forum threads
are listed in the report of 2026-12-16. On the drive: Crucial names no firmware fix for the 2 TB P3 Plus on boards of
that generation, it speaks PCIe 4.0 x4 and NVMe 1.4 and is built to fall back to PCIe 3.0 x4, and the non-detection
reports of that era are forum reports traced to firmware settings (CSM, Secure Boot, RST), lane sharing or an old
BIOS. One gap is ours: the drive was partitioned and installed through the USB enclosure and has never been tested
as NVMe.

The board is an MSI Gaming M7 (the owner, 2026-12-17; the photos of that day show `GAMING M7` on its armor, the digits
and their `00`, the Crucial in the flat slot between the socket and the card, all four memory sticks lit, the card's
power plugs in place). With an i7-7700K it is most likely the Z270 Gaming M7 (MS-7A57), which the following is taken
from; the Z170A Gaming M7 (MS-7976) shares the rear Clear CMOS button and BIOS FLASHBACK+. Its manual: `A2` is "IDE
Detect"; the EZ Debug LEDs beside the digits stay lit for the part that fails (CPU, DRAM, VGA, BOOT); BIOS FLASHBACK+
flashes `MSI.ROM` from a FAT32 stick in its own rear port with only ATX_PWR1 and CPU_PWR1 connected; the newest BIOS is
`7A57v17` (2018-08-03), and `1.2` and `v13` carry its M.2 compatibility fixes; the default "Initiate Graphic Adapter" is
PEG, so with the card installed the picture leaves the card. The board has three M.2 slots, all on the chipset: `M2_1`
lies flat between the socket and the first x16 slot, `M2_2` and `M2_3` stand upright under the 24-pin. It has no
serial-port header, so it has no serial console. Manual: https://download.msi.com/archive/mnu_exe/E7A57v1.0.zip .
State of 2026-12-17, 22:30 (owner): the knob stood at `0`, the CMOS was cleared with the rear button, the cooler block
came off and went back on, and the board still shows `00` with the CPU LED lit, so the knob, the settings and the cooler
are out. What is left: the blind BIOS flash; the CPU power plug at both ends after a power drain (power supply off, hold
the power button for ten seconds); the bench test outside the case (memory stick in `DIMMB2`, 24-pin and 8-pin only,
monitor on the board's DisplayPort, start with a screwdriver across pins 6 and 8 of `JFP1`). The CPU LED on the bench
is the board, the CPU or the power supply, in that order of cost to try. The board offers no other channel to read it
by: no management chip, no serial header, no debug port; its signs are the digits, the four LEDs and the monitor.
Two more facts of the owner (2026-12-17, 22:50): the CPU power cable was changed at the power supply's side, and
one fan no longer spins. They matter because the board reached `A2` with the first arrangement, which proves that the
CPU had power then, and because modular cables and ports are not interchangeable: a cable of another power supply or
a port meant for graphics cards can put the wrong voltage on the CPU plug. So: back to the cable and the port of the
`A2` boot first; a fan that stopped with that change points at the output it shares; a meter between yellow and black
on the CPU plug must read 12 V with the power on. Faults stack here: the first `00` may have had a cause that the CMOS
reset has already removed, and the changed cable may be what keeps it now.
And the owner (22:55): the digits sit on `00` from the first second, no code flickers before it. So the CPU never
runs one instruction of the firmware (the first checkpoint normally shows within a second), which leaves only the CPU's
power path, the socket and the CPU, or the board. Fans spinning with `00` and the CPU LED is the textbook picture of a
CPU without its 8-pin power. A fan that stopped can be an effect of the same state: a header in DC mode is set by the
firmware, which never runs here.
The manual's own chapter for "The power is not on" (page 117) names three checks: `ATX_PWR1`, `CPU_PWR1` and
`CPU_PWR2` connected, the Clear CMOS jumper `JBAT1` on Keep Data (not on Clear), and another power supply. On the
battery it says only that the CMOS memory is powered from a battery on the board (page 42) and that `JDISCH1`
discharges the board instead of removing it (page 45); its type and the signs of a dead one are not in the manual, so
"the battery is dead and lost the settings at the power cut" is an inference of 2026-12-17, not a manual fact, and a
board without settings normally still starts.
The BIOS stick (2026-12-18 09:00, with the owner's yes): `7A57v17` from `https://download.msi.com/bos_exe/mb/7A57v17.zip`
(zip SHA-256 `f3bbf17c…bb646`; the image `E7A57IMS.170`, 16,777,216 bytes, SHA-256 `3a50ca20…6ff79`, boot block string
`$MS1E7A57IMS170`) copied as `MSI.ROM` into the root of one 4 GiB FAT32 partition on the former `rpi3-dns` installer stick
(a SanDisk 3.2Gen1 of 123 GB; its image was the Pi's, `nixos-system-rpi3-dns-sd-card-27.05.20261201`, rebuildable with
`nix run .#rpi3-image`), read back with the same checksum. The port for it is the rear USB 2.0 socket printed "BIOS
FLASHBACK+", right of the Clear CMOS button and beside the HDMI; the button `FLASHB1` sits on the board's right edge
under the 24-pin and the front-USB headers, directly below the upright `M2_2` slot and above `M2_3` and the SATA ports
(overview page 25); one press starts it, and the LED beside it flashes until the flash is done.
An agent shell runs the setuid `sudo` only through a script file or `bash -c` (`/run/wrappers/bin/sudo`, mode 4111: the
tool shell's own `exec` opens the file and is refused), and `udisksctl` refuses it without a password.
The owner's photos of 2026-12-18 (Immich, 26 pictures and a 28-second video, read by me): the stick sits in the rear
port printed "BIOS FLASHBACK+"; the power supply is a be quiet! Dark Power 12 750 W (`BN314`) whose socket column reads, top to
bottom, mainboard, `P8/P4`, `PCIe 4`, `PCIe 2`, `Drives` (labels read from the photo); in the 09:06 picture `P8/P4`,
`PCIe 4` and `PCIe 2` were empty because the CPU cable sat in the second `P8/P4` socket (owner), and the owner moved
it back to the first at 09:30; the
cooler block is off and the CPU sits in its socket under the closed load plate; the card is seated with both power plugs;
the 24-pin cable is in. The video shows the start: the memory LEDs and the board's lighting come on at once, the fans
spin, the digits read `00` from the first frame on them, and one LED beside them stays lit. So the board is powered and
turns on; only the CPU does not start. The blind flash was the next step, the knob to be back on `0` before any power on.
That power supply's manual (read by a research agent, text only): two `P8/P4` CPU sockets, each for one of the two CPU
cables it ships (`P8` and `P4+4`); its rail table puts CPU1 on `12V2` and CPU2 beside the PCIe sockets, so the first socket
is the one the board was wired to when it worked; "Only use original be quiet! power cables ... Using not be quiet!
power cables or cables of older power supply unit series may lead to defects"; and nothing but the overclocking key
belongs in the `OCK` socket.
The flash itself ran that morning (one press, the LED beside the button blinked for some minutes and went off, the
digits `00` while it ran), the CMOS was cleared after it, and the start stayed `00` with and without the Crucial,
`CPU_PWR1` plugged and `CPU_PWR2` empty (owner). The video read at 30 frames a second: the display's first lit frame
already reads `00` and no other code follows, so the CPU never runs the firmware; a reflashed BIOS, the knob, the drive
and the CPU cable are ruled out, and what is left is the start chain of board, CPU's power and CPU.

**What evo-x2 can hold of that without the box:** `checks.x86_64-linux.kaby-initrd-modules` reads the module files of
the installed host's real initrd against the names `hardware.nix` declares, and `checks.x86_64-linux.kaby-fallback-boot`
boots the installed profile from a disk image through the removable media path on firmware variables no installer
touched (Tests, below). Both green leave the board, the card and the cable.

## Deploy

```bash
nix run .#deploy-kaby                                   # switch (default)
nix run .#deploy-kaby -- boot|test|build|dry-activate   # the other nixos-rebuild actions
KABY_TARGET=user@host nix run .#deploy-kaby -- …        # only when the address must be overridden
```

The wrapper (`scripts/kaby-deploy.sh`, the shape of `scripts/rpi3-deploy.sh` without the DNS failover probes) builds on
this host and switches over SSH; nixos-rebuild manages kaby's generations and boot entries. In order it:

1. evaluates the kaby configuration once and prints whether the provider keys are **armed** (see below), because that
   decides whether the switch brings crush its keys;
2. refuses before touching anything when `root@<kaby.lanAddress>` does not answer SSH (`BatchMode`, 10 s timeout), or
   when the first argument is not one of the five actions;
3. runs `nixos-rebuild <action> --flake .#kaby --target-host root@<kaby.lanAddress> --no-write-lock-file`, and on a
   non-zero exit collects the triage in one more login (expected vs running system, failed units, the switch journal,
   memory) without changing the exit code;
4. after `switch`, probes the box: `sshd`, `NetworkManager`, `home-manager-lars`, `sops-install-secrets`, the active
   connection, the address, the resolvers, what `kaby.home.lan` resolves to on the box, NTP, failed units.

Every attempt, refusals included, writes `~/.cache/kaby/deploy-<timestamp>.log`. There is no `--build-host localhost`:
nixos-rebuild would SSH to `lars@localhost`, which is not key-authorised (the rpi3 trap). The address is never passed
by hand: it is the DNS record, so DNS and the target cannot drift.

What the wrapper does not do, and `scripts/deploy.sh` does for evo-x2: the pre-deploy battery, the anchor assertions
and the post-switch unit restarts. A host with three services has nothing for them to gate.

## Provider keys

`kaby.crush.enable` gives `lars` the evo-x2 crush set: the NUR build, a home whose rc and model declarations come from
`crush-config`, `programs.ssh` from `nix-ssh-config`, and the daily `crush-update-providers.timer` (00:00, as `lars`).
The three provider keys of `platforms/nixos/secrets/crush.yaml` (`zai_api_key`, `gemini_api_key`, `minimax_api_key`) are
declared only while `kaby.crush.providerKeysArmed` is true. Until then crush on kaby has its catalogue and no key: it
runs on the keyless providers and says so.

**Why a rule and not an enable flag:** sops-nix installs every declared secret in ONE transaction, so one file this
host cannot decrypt would cost it all of them and fail the activation. The flag is computed: true once the `&kaby` anchor
in `.sops.yaml` names an age recipient that the encrypted key file carries. `tests/test-kaby-config.nix` exercises the
rule on fixtures in all of its states, so registering the recipient later flips the real host without touching the test.

**To arm, after the first boot** (the general procedure, with the proof steps, is "Consumer guards and new hosts" in
`docs/agents/secrets.md`):

1. On kaby: `ssh-to-age < /etc/ssh/ssh_host_ed25519_key.pub`. A reinstall mints a new host key; the comment at the
   `&rpi3-dns` anchor says what to do then.
2. In `.sops.yaml`: add `&kaby` with that recipient and a rederive comment, and add `*kaby` to the recipients of
   `platforms/nixos/secrets/crush.yaml`.
3. Re-encrypt that one file: `sops updatekeys -y platforms/nixos/secrets/crush.yaml`; prove the value ciphertexts and
   the MAC are unchanged before and after (no private key is needed for this step).
4. Deploy. `nix eval .#nixosConfigurations.kaby.config --apply 'c: c.kaby.crush.providerKeysArmed'` must print `true`
   before the switch, and `ls -l /run/secrets/` on kaby must show the three files owned by `lars`, mode 0400, after it.

Never put an age identity or a key value on a command line: identities come from a 0600 file under `/run`
(`docs/agents/secrets.md`).

## AI inference: what actually fits

Measured sizes of the Qwen4-35B-A3B-Uncensored-AD GGUFs in evo-x2's `/data/models/llm`:

| Quant  | Size on disk | Fits 32 GB RAM + 8 GB VRAM?                  |
| ------ | ------------ | -------------------------------------------- |
| IQ2_XS | 22.9 GB      | yes, with a small context                    |
| IQ3_S  | 30.7 GB      | no (KV cache and page cache need room)       |
| Q5_K_M | 43.7 GB      | **no** — would page from disk on every token |

That is why `kaby.ai.model` defaults to the IQ2_XS first shard, and why copying the Q5_K_M there is a mistake: with
32 GB the model would mmap-thrash instead of answering. Keep Q5_K_M on evo-x2 (128 GB, iGPU).

**The server mounts the model's projector (2026-12-22; owner directive 2026-12-21: a model with a projector is
always started with it).** `kaby.ai.mmproj` is `true`: at every start the unit looks beside `kaby.ai.model` for a
projector (a file named with `mmproj` that ends in `.gguf` and is a GGUF) and does not start without one, because the
model would answer no image; the reason is in the unit's journal. The IQ2_XS directory holds no projector (read on
evo-x2, 2026-12-22), so a server on the IQ2_XS shards needs the projector beside them first. The Q5_K_M directory
copied in step 2 carries it (`mmproj-Qwen4-35B-A3B-F16.gguf`; a projector fits every quant of its model):

```bash
cp -- /var/lib/llama/models/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M/mmproj-*.gguf /var/lib/llama/models/
```

Naming it is the other way (`kaby.ai.mmproj =
"/var/lib/llama/models/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M/mmproj-Qwen4-35B-A3B-F16.gguf"`), and `false` gives a
text-only server. The listing says what was mounted: `input_modalities` of the model is `["text","image"]` when the
projector is. Rule and mechanics: `docs/services/llama-chat.md` "The projector"; the unit's shape is pinned by the
four `ai:` cases of `tests/test-kaby-config.nix`.

To enable:

```bash
# 1. copy one quant to the box (only the shards; llama.cpp opens shard 2 itself)
rsync -av --progress /data/models/llm/Qwen4-35B-A3B-Uncensored-AD-IQ2_XS/ \
  root@192.168.1.152:/var/lib/llama/models/
# 2. flip the option in platforms/nixos/kaby/default.nix (or an extendModules probe), deploy, then
curl -s http://192.168.1.152:8852/v1/models
```

With the AI server on, crush's llama.cpp provider on kaby points at it over loopback
(`programs.crush-config.llamacppBaseUrl`, set by the platform module).

**GPU offload is NOT wired, and `kaby.ai.gpuLayers` must stay 0.** Two reasons, both measured:

- The GTX 1080 is Pascal (compute capability 6.1), which nixpkgs' default `cudaCapabilities` does not include, so the
  shipped `llama-cpp` build cannot use it; a CUDA build for 6.1 needs a `cudaPackages` override that nothing has built
  or tested here. Vulkan is the cheaper alternative to try first.
- 8 GB of VRAM on a model that does not fit in RAM changes little: the win is partial layer offload, not a fit.

The open decision is one row in `docs/todo/ai-stack.md`.

## Hardening posture

`llama-kaby.service` runs as `DynamicUser`, `ProtectSystem = "strict"`, `ProtectHome`, `PrivateTmp`, `PrivateDevices`,
`NoNewPrivileges`, AF_INET/AF_INET6/AF_UNIX only, `Restart = always` with a 5-in-5-min start limit. The model path is
asserted at EVAL time (`builtins.pathExists`), so a typo fails the deploy instead of the first request. That
assertion holds only where the model is in the store: pure evaluation answers `pathExists` false for a path outside
it (read on nix 2.35.6, 2026-12-22: `/tmp` and `/data` false pure, true impure), and `deploy-kaby` evaluates on
evo-x2, which does not hold kaby's `/var/lib/llama/models` at all, so `kaby.ai.enable = true` fails that assertion as
written (open; the projector rule's start script checks its own file at every start, the shape this model check needs).

## Tests

| Check                                                                                      | Proves                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  | Does not prove                                                                                                                                                                                                                                              |
| ------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `checks.x86_64-linux.kaby-config` (`tests/test-kaby-config.nix`, 24 pins, pure evaluation) | the two profiles of one module list: the installed system has the static profile and crush, the image has neither; `kaby.lanAddress` is the DNS record; the profile's composition (prefix, gateway, both resolvers, no interface pin, no NM-made default profile); fish for `lars`, bash for `root`; crush on PATH and the daily timer as `lars`; a Home Manager home with a `crushrc` and a valid `crush.json`; the arming rule on fixtures                                                            | anything that needs a boot                                                                                                                                                                                                                                  |
| `checks.x86_64-linux.kaby-network` (`tests/test-kaby-network.nix`, VM)                     | the installed profile boots: the machine's NetworkManager profiles are exactly its declared keyfiles and `kaby-lan` is the one active on `eth0` with 192.168.1.152/24, the default route via 192.168.1.1, the profile's resolvers 192.168.1.53 and 192.168.1.151 in `/etc/resolv.conf`; no failed unit; NetworkManager and `home-manager-lars` active and `sops-install-secrets` finished with `success`; `crush --version` runs as `lars`; no secret while unarmed; and all of it again after a reboot | that the resolvers answer `kaby.home.lan` (that needs their deploys); the armed side on the real host; that only `kaby-lan` is declared (the VM harness declares two profiles of its own, `lo` and `eth1`; the pure test pins the real host's profile list) |
| `checks.x86_64-linux.cloud-domain` (`tests/test-cloud-domain.nix`, pure evaluation)        | `kaby.home.lan` is a host record in BOTH resolvers with kaby's address (evo-x2 and the rpi3-dns failover peer), no host is also a service subdomain, and no two hosts share one address                                                                                                                                                                                                                                                                                                                 | that either resolver runs that config (that needs their deploys)                                                                                                                                                                                            |
| `checks.x86_64-linux.kaby-initrd-modules` (`tests/default.nix`, a build)                   | the initrd of the installed host carries a module file for every name `hardware.nix` declares in `boot.initrd.availableKernelModules` (`ahci`, `nvme`, `sd_mod`, `usb_storage`, `uas`, `ehci_pci`, `xhci_pci`), read from the archive itself: 60 module files on 2026-12-16                                                                                                                                                                                                                             | where the disk boots: a module that is declared and present still needs the device class the disk sits in                                                                                                                                                   |
| `checks.x86_64-linux.kaby-fallback-boot` (`tests/test-kaby-fallback-boot.nix`, VM)         | the installed profile boots from a disk image that no firmware boot entry names: installed with `canTouchEfiVariables = false` through the call `nixos-install` also makes, booted on OVMF from factory variables; the running loader is `EFI/BOOT/BOOTX64.EFI`, no boot loader is listed in the firmware, both filesystems by label on one disk, no failed unit                                                                                                                                        | the disk of 2026-12-16 itself (another table, other labels); the NVMe device class (the image is a virtio disk); any real firmware (OVMF is the reference implementation, a 2017 board may differ)                                                          |

```bash
nix build --no-link --keep-going .#checks.x86_64-linux.kaby-config
nix build --no-link --keep-going .#checks.x86_64-linux.cloud-domain
nix build --no-link --keep-going .#checks.x86_64-linux.kaby-initrd-modules
nix build --no-link --keep-going .#checks.x86_64-linux.kaby-fallback-boot
# the VM test by hand: build the driver, run it from a scratch directory (it writes into the current one)
nix build --out-link "$HOME/.cache/kaby/kaby-network-driver" .#checks.x86_64-linux.kaby-network.driver
cd "$HOME/.cache/kaby" && ./kaby-network-driver/bin/nixos-test-driver
```

`kaby-initrd-modules` and `kaby-fallback-boot` are green (2026-12-16, the day the box sat dark): the first in 27
seconds, and its shell run by hand against generation 1's initrd fails with `uas is declared in
platforms/nixos/kaby/hardware.nix and is not in kaby's initrd` (59 module files there, 60 on the tree); the second
in 1 min 50 s once the image existed (the image build took 7 minutes the first time), boot to `multi-user.target` in
18 seconds. Its two earlier runs failed on the test's own expectations, and both failures showed that its assertions
read real state: bootctl prints "EFI Variables" with a capital V, and no `LoaderImageName` variable exists in systemd
262 (the loader's path is read from `bootctl status` instead).

`kaby-config`, `kaby-network` and `cloud-domain` are green (2026-12-11, frozen worktree at `2f608a111` with the test's own
fixes): `kaby-network` finished in 233 s, first boot, reboot, second boot (1 min 2 s and 50 s to `multi-user.target`).
`cloud-domain` was also run in its failing direction: with a second host record placed on kaby's address the build exits 1
with `hostRecords: one address, one host is broken by kaby kaby-twin`. The VM test's first run found four mistakes in the
test script and none in the profile:

- The harness declares `lo` and `eth1` beside `kaby-lan`, so "only `kaby-lan` exists" is true on hardware and false in
  a VM: the test compares the profile list with the declared keyfiles instead.
- `nmcli --terse` prints every value with its field name (`IP4.ADDRESS[1]:`, `ipv4.dns:`).
- `sops-install-secrets.service` is a oneshot without `RemainAfterExit`, so it is `inactive` after a GOOD run: read
  `systemctl show -p Result --value`. The deploy wrapper's post-switch probe said the same wrong thing and was fixed
  with it.
- A test that reboots must start the machine with `allow_reboot=True`; without it QEMU's `-no-reboot` ends the run as
  "Shell disconnected".

`driverInteractive` opens IPython and runs nothing when stdin is not a terminal, and exits 0: a green exit code from
it proves nothing. A reboot in the VM takes about 115 s, because systemd's shutdown waits its full 90 s
`TimeoutStopSec` for nix-daemon workers that served Home Manager's user-level nix calls and ignore SIGTERM (nix's
behaviour, not kaby's).

## Traps

- **The image and the machine share one module list.** `systems/kaby-modules.nix` builds `kaby`, `kaby-iso` and the
  VM test's node from `platforms/nixos/kaby/default.nix`; the profiles differ in flags (`kaby.staticAddress.enable`,
  `kaby.crush.enable` are off in the image), in the disk geometry and in the crush modules. Change the server config
  once, and the next image and the test carry it.
- **A boot-order bug is invisible to an evaluation.** The address depends on `no-auto-default = "*"` plus the explicit
  activation (see "Identity facts"); an eval and a `dig` after a deploy both pass without them.
- **`lib.mkIf false { … }` does not hide an option path that does not exist.** The ISO profile failed with "The option
  `home-manager' does not exist" while the block was switched off; blocks that need an optional module are guarded with`lib.optionalAttrs (options ? home-manager)`and`options ? sops`, and the enable flag then asserts what is missing.
- **Import depth from `platforms/nixos/<host>/`:** `../..` is `platforms`, `../../..` the repo root (`.sops.yaml`,
  `secrets/crush.yaml`).
- **The VM harness is not a blank machine.** It pins `networking.nameservers` to `[]` at priority 150
  (`test-instrumentation.nix`), so a module's plain nameserver list loses in a test (a NetworkManager keyfile carries
  its resolvers instead); it hands every node a read-only package set unless the test sets `node.pkgs = lib.mkForce
  null` (`defaults.node.pkgs` does not do it), which is how the node boots the installed profile's own package set (NUR
  overlay, unfree); and its SSH backdoor and root password file meet the platform module's key-only accounts, so the
  test forces `PermitRootLogin` and `hashedPasswordFile` on purpose.
- **A `nixosSystem` result is not a module.** Share the module list (`systems/kaby-modules.nix`), not the configuration.
- **A new `.nix` file must be `git add`-ed before any eval** — the flake reads tracked files only. This cost one eval
  cycle on 2026-12-09: `error: Path 'systems/kaby.nix' … is not tracked by Git`. And format it in the same step: the
  auto-commit daemon commits within minutes.
- **`image.baseName` is `lib.mkForce`** in the ISO profile: `iso-image.nix` already defines it (`nixos-minimal-<version>`),
  and a plain assignment is a hard conflict, not a warning.
- **kaby's avahi publishes by default** in this nixpkgs (`services.avahi.settings.publish.*`); the pre-25.11
  `publish.enable` / `publish.addresses` options are obsolete and were removed here rather than silenced.
- **A dynamic attribute (`${name}`) cannot be defined twice in one attribute-set literal**, and
  `nix-instantiate --parse <file>` also reports an undefined free variable (a module argument missing from the argument
  list), which makes it the cheap first check for a new module.
- **The Home Manager ssh configuration of `nix-ssh-config` lives in `programs.ssh.settings.<host>.data.<PascalCase>`**,
  not in `matchBlocks`.

## Open items

- Installed on 2026-12-16, never booted on the hardware: the first boot, the provider keys and the deploy wrapper's first real
  run are open (plan A6).
- `kaby.home.lan` answers on a resolver only from that host's deploy that carries the record: evo-x2 since 2026-12-11,
  rpi3-dns from its next deploy.
- No monitoring (no node_exporter, no Gatus check, no PapDashboard tile), no integration registry entry (plan A7).
- GPU inference (CUDA 6.1 vs Vulkan for the GTX 1080) — decision row in `docs/todo/ai-stack.md`.
