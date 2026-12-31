## What

A bootable image that is a workbench, not an installer: `nixosConfigurations.live-iso` plus a `live-iso` app, built like `kaby-iso` but with no host behind it. Three tool groups, each behind its own `enable`:

| Group    | On the stick                                                                                                                                                                    | For                                                                                                          |
| -------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ |
| `rescue` | `rsync`, `ntfs-3g`, `dislocker`, `cryptsetup`, `testdisk`, `ddrescue`, `smartmontools`, `nvme-cli`, `hdparm`, `parted`, `cifs-utils`, `sshfs`, `dua`, `pv`                      | pulling user data off a machine whose OS I cannot log into (today: a 2019 Dell on Windows 10, password gone) |
| `crush`  | NUR `crush`, the `crush-config` Home Manager module, `gh`, `jj`, LSPs                                                                                                           | doing the work on the machine being rescued instead of walking back to evo-x2                                |
| `bench`  | `bench-run` and its pinned toolchain: sysbench, stress-ng, 7-Zip, openssl, zstd, xz, gzip, bzip2, hyperfine, nbench, UnixBench, stressapptest, fio, dmidecode, lshw, lm-sensors | one tool build for every CPU I own, the precondition for comparing raw results                               |

## Why

File and line references are at `8d856200c`.

- `kaby-iso` is not that stick. It imports the whole kaby platform module (`systems/kaby-modules.nix:45`) and switches crush off for the image because there is no host key to read a secret (`systems/kaby-modules.nix:46-51`; the key path is `/etc/ssh/ssh_host_ed25519_key`, `platforms/nixos/kaby/default.nix:566`).
- The stock installer adds only `rsync` to its default packages (nixpkgs `80fcfcdace9`, `nixos/modules/installer/cd-dvd/installation-cd-base.nix:50-52`). Everything else is pulled at run time on the machine being rescued, and `nbench` and `geekbench` are unfree with no binary-cache build: evo-x2 compiled both locally today.
- Results from different CPUs compare only on an identical tool closure. `bench-run` pins that closure (draft at `/mnt/pool/archive/cpu-benchmarks/`); an image is the same closure, already there.
- Nothing tracks it: no issue, open or closed, matches `iso`, `live usb` or `rescue`; `TODO_LIST.md`, `ROADMAP.md` and `FEATURES.md` carry no live-USB or benchmark row. The autoinstaller stays parked in `docs/agents/stability.md:340`.

## Steps

- [ ] `systems/live-iso.nix` in the `profile = "iso"` shape of `systems/kaby.nix:8-14`: `installation-cd-minimal.nix` plus the three tool groups, no platform module, DHCP.
- [ ] `live-iso` app next to `kaby-iso` (`flake/parts/apps.nix:143`), building `.config.system.build.isoImage` into `result-live-iso`.
- [ ] sshd up at boot, root by baked key only. Unlike `kaby-iso` (`systems/kaby-modules.nix:106,111`: empty root password, root autologin), because a rescue stick gets plugged into other people's networks. Console autologin stays as the fallback.
- [ ] A writable data partition on the stick for the SSH host key and the results directory. Its key is generated when the stick is provisioned and registered as a sops recipient, so the existing crush wiring works unmodified (`platforms/nixos/kaby/default.nix:497`: NUR binary at `:519`, Home Manager home, `zai_api_key`, `gemini_api_key`, `minimax_api_key`). Nothing secret in the image.
- [ ] Lift that crush block out of `platforms/nixos/kaby/` into a module that kaby and `live-iso` both import.
- [ ] `bench-run` into `pkgs/bench-run/`; its tool list becomes `live-iso.bench`.
- [ ] CI builds the image on change to the profile and uploads it as an artifact.
- [ ] Gates stay green: nix-import-lint reachability, doc-counts re-stamp, FEATURES row.

## To verify

- `nix flake check` green.
- `nix run .#live-iso` on evo-x2 writes `result-live-iso/*.iso`, and that file boots on the Dell over UEFI.
- `ssh root@<ip>` succeeds with the baked key before anyone touches the console.
- `bench-run --list` prints the suite with the network cable pulled; a full run leaves `manifest.tsv`, `freq-temp.log`, `environment/` and `raw/` on the data partition.

## Open questions

- Console only, or Niri on the stick as well?
- Persistence partition plus a provisioning step, or a key prompt at boot?
- Where do the skills come from on a machine without `~/projects/SKILLS`?
- `geekbench` stays opt-in: unfree, and `geekbench7 --help` lists no offline flag, so every run lands on the public Geekbench Browser.

Out of scope: the autoinstaller (`docs/agents/stability.md:340`), GPU benchmarks, aarch64.

💘 Generated with Crush
