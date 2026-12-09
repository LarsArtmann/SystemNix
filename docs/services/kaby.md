# kaby: retired gaming PC as a home server (runbook)

**Host config:** `systems/kaby.nix` (host assembly, two profiles) + `platforms/nixos/kaby/default.nix` (server config, options `kaby.desktop.enable`, `kaby.ai.enable`) + `platforms/nixos/kaby/hardware.nix` (labelled disk geometry and the boot loader)
**Image app:** `nix run .#kaby-iso` → `result-kaby-iso` (`nixosConfigurations.kaby-iso.config.system.build.isoImage`)
**Created:** 2026-12-09, in tree and eval-green, never installed and never booted. Nothing about this host is verified on real hardware yet.

## Role

The house's second x86 box, replacing nothing: an Intel i7-7700K (Kaby Lake, 4 cores / 8 threads), 32 GB DDR4-2400, a
GeForce GTX 1080 (GP104, 8 GB) and whatever SSD the machine already has. It is a quiet server with an optional desktop:

| Posture | Option | What runs |
| ------- | ------ | --------- |
| server (default) | none | sshd, NetworkManager, avahi, zram, no display manager, no GPU driver |
| desktop | `kaby.desktop.enable = true` | greetd + tuigreet, niri, pipewire, xdg-desktop-portal-gtk, the NVIDIA driver, `foot`, xwayland-satellite |
| AI | `kaby.ai.enable = true` | `llama-kaby.service`: llama.cpp's `llama-server`, OpenAI-compatible, CPU only, port `ports.llama-kaby` (8852), firewall-opened on the LAN |

Deliberately absent: Home Manager, the evo-x2 service catalogue, the `modules/nixos/services/*` auto-discovery, DankMaterialShell, Steam, any monitoring
(evo-x2 scrapes nothing here yet), and sops (this host holds no secret). The box has to be debuggable at a desk three
rooms away, so it carries nothing it does not need.

**The desktop posture needs a password.** greetd authenticates through PAM/tuigreet, so a key-only account cannot log in
graphically: run `passwd lars` on the box (or `nixos-enter --root /mnt -c 'passwd lars'` during the install) BEFORE
flipping `kaby.desktop.enable`. SSH stays key-only either way, and the password is never stored in this repo.

## Identity facts

- **Name:** `kaby`. There is NO `home.lan` record for it, on purpose: dnsblockd's local zone resolves every
  `*.home.lan` name to evo-x2 (192.168.1.150), so `kaby.home.lan` would be a lie until a per-host record exists.
  Reach it as **`kaby.local`** (avahi/mDNS, `services.avahi.nssmdns4`), or by address.
- **Network:** NetworkManager, DHCP. It is enabled in the server posture too, so moving the box to a static lease is
  `nmcli` on the box rather than a second DHCP implementation in the config (`networking.useDHCP` must stay false while
  NM owns the interface).
- **Users:** `lars` (uid 1000, `wheel`) and `root`, both key-only (`hashedPassword = "!"`, the two keys rpi3-dns also
  authorises). `mutableUsers = false`, `security.sudo.wheelNeedsPassword = false`. Set a password on the box with
  `passwd` if a password login is ever wanted — that is a local act, not a repo secret.
- **Swap:** zram only (`memoryPercent = 50`, zstd), no disk swap.
- **ZFS:** disabled (`boot.supportedFilesystems.zfs = mkForce false`).

## Install (one boot from the image)

The image carries this flake at `/etc/kaby-flake`, so installing does not need a clone of this (private) repo on a box
that has no key for it. The store paths still come from the network, so the installer ISO needs internet.

1. Build the image on evo-x2: `nix run .#kaby-iso` (1.6 GB measured 2026-12-09; `result-kaby-iso/iso/nixos-kaby.iso`).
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
   nixos-install --flake /etc/kaby-flake#kaby --no-root-password
   ```

   `--no-root-password` is correct here: root is key-only. Give `lars` a password before rebooting if a console login is
   wanted: `nixos-enter --root /mnt -c 'passwd lars'`.
5. Reboot. The box comes up on DHCP, answers `kaby.local` and `ssh root@kaby.local`.

**Legacy/CSM boot:** `hardware.nix` uses systemd-boot, which needs UEFI. A box set to legacy boot needs
`boot.loader.grub` instead — swap the loader there, do not fight the firmware.

## Deploy after the first install

There is **no deploy wrapper yet** (`nix run .#deploy-kaby` does not exist; the rpi3 wrapper is rpi3-specific). Until one
lands, deploy from evo-x2 with the explicit target:

```bash
nixos-rebuild switch --flake .#kaby --target-host root@kaby.local --build-host localhost --no-write-lock-file
```

`--build-host localhost` builds on evo-x2 (kaby has no business compiling nixpkgs) and copies the closure. Verify with
`ssh root@kaby.local 'readlink /run/current-system'` against
`nix eval --raw .#nixosConfigurations.kaby.config.system.build.toplevel`.

## AI inference: what actually fits

Measured sizes of the Qwen4-35B-A3B-Uncensored-AD GGUFs in evo-x2's `/data/models/llm`:

| Quant | Size on disk | Fits 32 GB RAM + 8 GB VRAM? |
| ----- | ------------ | --------------------------- |
| IQ2_XS | 22.9 GB | yes, with a small context |
| IQ3_S | 30.7 GB | no (KV cache and page cache need room) |
| Q5_K_M | 43.7 GB | **no** — would page from disk on every token |

That is why `kaby.ai.model` defaults to the IQ2_XS first shard, and why copying the Q5_K_M there is a mistake: with
32 GB the model would mmap-thrash instead of answering. Keep Q5_K_M on evo-x2 (128 GB, iGPU).

To enable:

```bash
# 1. copy one quant to the box (only the shards; llama.cpp opens shard 2 itself)
rsync -av --progress /data/models/llm/Qwen4-35B-A3B-Uncensored-AD-IQ2_XS/ \
  root@kaby.local:/var/lib/llama/models/
# 2. flip the option in platforms/nixos/kaby/default.nix (or an extendModules probe), deploy, then
curl -s http://kaby.local:8852/v1/models
```

**GPU offload is NOT wired, and `kaby.ai.gpuLayers` must stay 0.** Two reasons, both measured:

- The GTX 1080 is Pascal (compute capability 6.1), which nixpkgs' default `cudaCapabilities` does not include, so the
  shipped `llama-cpp` build cannot use it; a CUDA build for 6.1 needs a `cudaPackages` override that nothing has built
  or tested here. Vulkan is the cheaper alternative to try first.
- 8 GB of VRAM on a model that does not fit in RAM changes little: the win is partial layer offload, not a fit.

The open decision is one row in `docs/todo/ai-stack.md`.

## Hardening posture

`llama-kaby.service` runs as `DynamicUser`, `ProtectSystem = "strict"`, `ProtectHome`, `PrivateTmp`, `PrivateDevices`,
`NoNewPrivileges`, AF_INET/AF_INET6/AF_UNIX only, `Restart = always` with a 5-in-5-min start limit. The model path is
asserted at EVAL time (`builtins.pathExists`), so a typo fails the deploy instead of the first request.

## Traps

- **The image and the machine share one module.** `systems/kaby.nix` builds both `kaby` and `kaby-iso` from
  `platforms/nixos/kaby/default.nix`; the installer profile only differs in that `hardware.nix` is not imported and the
  accounts are unlocked. Change the server config once, and the next image carries it.
- **`builtins.pathExists hardware`** guards the hardware import: without it, the ISO profile (and every eval on a fresh
  checkout) would fail on a file the installed profile owns.
- **A new `.nix` file must be `git add`-ed (or `git add -N`-ed) before any eval** — the flake reads tracked files only.
  This cost one eval cycle on 2026-12-09: `error: Path 'systems/kaby.nix' … is not tracked by Git`.
- **`image.baseName` is `lib.mkForce`** in the ISO profile: `iso-image.nix` already defines it (`nixos-minimal-<version>`),
  and a plain assignment is a hard conflict, not a warning.
- **kaby's avahi publishes by default** in this nixpkgs (`services.avahi.settings.publish.*`); the pre-25.11
  `publish.enable` / `publish.addresses` options are obsolete and were removed here rather than silenced.

## Open items

- Never installed, never booted: everything above is eval-green only.
- No deploy wrapper (`deploy-kaby`), no monitoring (no node_exporter, no Gatus check, no PapDashboard tile), no DNS record,
  no offsite inclusion.
- GPU inference (CUDA 6.1 vs Vulkan for the GTX 1080) — decision row in `docs/todo/ai-stack.md`.
