# broadwell: the Latitude E5450 laptop at the desk (runbook)

**Host config:** `systems/broadwell.nix` (host assembly) + `systems/broadwell-modules.nix` (the module list per profile) + `platforms/nixos/broadwell/default.nix` (the core config, options `broadwell.desktop.enable`, `broadwell.crush.enable`) + `platforms/nixos/broadwell/desktop.nix` (labwc, Helium, foot, greetd) + `platforms/nixos/broadwell/hardware.nix` (labelled disk geometry and the boot loader) + `platforms/nixos/broadwell/home.nix` (the primary user's Home Manager home)
**Deploy app:** `nix run .#deploy-broadwell` (`scripts/broadwell-deploy.sh`)
**Created:** 2026-12-11, in tree. The install procedure below is the one prepared the same day; whether the machine runs it is checked with `ssh root@192.168.1.47 readlink /run/current-system`.

## Role

A laptop for the desk: SSH for the owner, a light desktop, and crush for the primary user. The machine is a Dell Latitude
E5450: Intel Core i5-5300U (Broadwell, 2 cores / 4 threads), 8 GB RAM, a Samsung SSD 850 EVO 500 GB on SATA, Intel HD
Graphics 5500 for the panel, a GeForce 830M dGPU that is parked (nouveau blacklisted), an Intel Wireless 7265 for WiFi
and Bluetooth, UEFI boot. The desktop is the Raspberry Pi 3's (labwc + Helium + foot), re-sized for 8 GB.

| Posture | Option | What runs |
| ------- | ------ | --------- |
| desktop (default) | `broadwell.desktop.enable = true` in the `system` profile | greetd autologin for `lars`, labwc, Helium, `foot`, PipeWire |
| crush | `broadwell.crush.enable = true` | the NUR build, a Home Manager home whose rc comes from crush-config, the daily provider-catalog timer, the three provider keys once armed |

Deliberately absent: DankMaterialShell, Quickshell, steam, every AI server, the evo-x2 service catalogue, any monitoring,
and static addressing.

## Identity facts

- **Name:** `broadwell`, domain `home.lan`. `broadwell.local` works via avahi (`services.avahi.nssmdns4`).
- **Network:** NetworkManager with DHCP on ethernet and wifi, no static profile (a laptop roams). The address is a DHCP
  lease of the LAN router (192.168.1.47 on 2026-12-11), published as `hostRecords.broadwell` in
  `platforms/common/dns-local.nix`. The host does NOT configure its interface from that record, so the record is true
  only while the router keeps the lease: if the address changes, change the one line.
- **Users:** `lars` (uid 1000, `wheel`, plus `video`, `audio`, `networkmanager` while the desktop is on) and `root`,
  both key-only (`hashedPassword = "!"`, the two keys rpi3-dns and kaby also authorise). `mutableUsers = false`,
  `security.sudo.wheelNeedsPassword = false`, `PasswordAuthentication = false` on sshd.
- **Swap:** zram only (`memoryPercent = 50`, zstd), no disk swap (`swapDevices = [ ]`).
- **ZFS:** disabled (`boot.supportedFilesystems.zfs = mkForce false`).
- **stateVersion:** `27.05` (the nixpkgs pin's release at install time; the other small hosts carry 25.11).
- **Desktop login:** the desktop logs `lars` in without a password (greetd autologin). SSH stays key-only.

## Install

The toplevel is not built on the laptop. It is built on evo-x2 and copied over:

```bash
nix build --no-link --print-out-paths .#nixosConfigurations.broadwell.config.system.build.toplevel
NIX_SSHOPTS='<ssh options with the key>' nix copy --to ssh://root@<ip> <toplevel>
```

Preconditions:

- The data copy and the full disk image exist: `/mnt/pool/archive/finn-2019-laptop` and
  `/mnt/pool/archive/finn-2019-laptop-disk-image-2026-12-11`.
- The laptop runs on mains.
- The installer's store is RAM-backed, so the closure needs free memory: stop the desktop with
  `systemctl isolate multi-user.target` first.

Then, on the laptop, booted from the stock NixOS installer with sshd:

```bash
sgdisk --zap-all /dev/sda
parted -s /dev/sda mklabel gpt \
  mkpart ESP fat32 1MiB 1025MiB set 1 esp on \
  mkpart root btrfs 1025MiB 100%
mkfs.fat -F 32 -n broadwell /dev/sda1
mkfs.btrfs -L nixos-broadwell /dev/sda2
mount /dev/disk/by-label/nixos-broadwell /mnt
mkdir -p /mnt/boot
mount /dev/disk/by-label/broadwell /mnt/boot
nixos-install --system /nix/store/<toplevel> --root /mnt --no-root-password --no-channel-copy
```

The installed config mounts **labels, not UUIDs** (`hardware.nix`), so the two labels `nixos-broadwell` and
`broadwell` ARE the contract. The ESP carries the bare hostname, not `broadwell-esp`: a FAT volume label is 11
characters at most, and `mkfs.fat` refuses a longer one. `--no-root-password` is correct: root is key-only.

End with: power off, remove the stick, power on.

## Deploy

```bash
nix run .#deploy-broadwell
```

The app builds on this host, copies the closure and switches there. `BROADWELL_TARGET=user@host` overrides the target.
The manual form:

```bash
nixos-rebuild switch --flake .#broadwell --target-host root@192.168.1.47 --build-host localhost --no-write-lock-file
```

Verify with `ssh root@192.168.1.47 readlink /run/current-system` against
`nix eval --raw .#nixosConfigurations.broadwell.config.system.build.toplevel`.

## Desktop

What the labwc session gives:

- `foot` on W-Return; a `foot` is also started by the session's autostart.
- Helium on W-b and from the Super menu (`systemctl --user start helium.service`).
- Volume and brightness keys via `pamixer` and `brightnessctl` (raise, lower, mute; +5%, 5%-).
- Poweroff on the power key (`XF86PowerOff`); lid closes to suspend (`services.logind.lidSwitch = "suspend"`).

Memory limits (`desktop.nix`): the session slice `user-1000` has `MemoryHigh = "4G"`, `MemoryMax = "6G"`; the Helium
user service has `MemoryHigh = "2G"`, `MemoryMax = "3G"`; neither may use swap (`MemorySwapMax = 0`).

For a password prompt instead of autologin, replace the greetd session with a greeter; that is out of scope here.

## Provider keys

crush gets its three keys (`zai_api_key`, `gemini_api_key`, `minimax_api_key`) from
`platforms/nixos/secrets/crush.yaml` only once two things hold:

1. `.sops.yaml` has an `&broadwell` anchor with the laptop's age recipient (`ssh-to-age` of its
   `/etc/ssh/ssh_host_ed25519_key.pub`).
2. That recipient is in the encrypted file: `sops updatekeys platforms/nixos/secrets/crush.yaml`.

Until then the secrets are not declared and crush runs on the keyless providers. `nix run .#deploy-broadwell` says
which state it is.

## Traps

- **`builtins.pathExists hardware`** guards the hardware import: without it every eval of the `vm` profile (and every
  eval before the file is tracked) would fail on a file only the installed profile owns.
- **A new `.nix` file must be `git add`-ed (or `git add -N`-ed) before any eval** (as for kaby): the flake reads
  tracked files only.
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

## Open items

- Never installed at the time of writing; nothing is verified on real hardware.
- No monitoring, no offsite inclusion.
- The labwc desktop is a second copy of `platforms/nixos/rpi3/desktop.nix` (candidate for one shared module).
- No battery warning in the session (labwc has no bar).
- TLP or power-profiles not configured.
- The CMOS coin cell is probably dead (clock was five years off at boot; NTP fixes the clock after every boot).
