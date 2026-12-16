# SystemNix issue draft: stop snapshotting AI models

Title: btrbk: stop snapshotting AI models on evo-x2 (/data/models rides the data snapshot and would reach the pool)

---
## Why

`/data/models` (128G, `du -sh`, 2026-12-16) is a plain directory inside the `/data` toplevel, so btrbk snapshots it every night at 23:30 and would send it to the pool. The exclude doctrine of 2026-11-03 (T-02: never pool-backup re-downloadable AI models) carved out `/data/ai`, `/data/SteamLibrary` and `/data/gcs-staging` as nested subvolumes. `/data/models` was left out.

```
$ btrfs subvolume show /data/models
ERROR: Not a Btrfs subvolume: Invalid argument
```

What it costs, measured today on evo-x2. I replaced one 11.5 GB model copy with a hard link and freed nothing, because the removed inode lives on in the last snapshot (`stat -c '%i %h %s %n'`):

```
38548881 2 11520258240 /data/models/llm/Qwen4-35B-A3B-Uncensored-AD-IQ2_XS/Qwen4-35B-A3B-Uncensored-AD-IQ2_XS-00002-of-00002.gguf
38548881 2 11520258240 /data/models/llm/Qwen4-35B-A3B-Uncensored-AD-IQ3_S/Qwen4-35B-A3B-Uncensored-AD-IQ3_S-00002-of-00002.gguf
38548904 1 11520258240 /data/.snapshots/data.20261215T2330/models/llm/Qwen4-35B-A3B-Uncensored-AD-IQ3_S/Qwen4-35B-A3B-Uncensored-AD-IQ3_S-00002-of-00002.gguf
```

`df -h /data` printed 238G free before the removal and still after it; `btrfs filesystem usage /data` shows `Free (statfs, df): 237.86GiB` six and nine minutes later. In general every model download, replacement or deletion stays allocated in each of the five snapshots under `/data/.snapshots` (`data.20261116T2330` to `data.20261215T2330`) until that snapshot expires, up to `14d 4w`.

## Source-level cause

`platforms/nixos/system/snapshots.nix:771-786` at `12447dc23`: the `data` instance snapshots `subvolume."."` and sends it to the pool. Nested subvolumes are skipped by btrfs (`snapshots.nix:762-763`); a plain directory is not.

```nix
        volume."/data" = {
          snapshot_dir = "/data/.snapshots";
          subvolume."." = {
            target = "/mnt/pool/backups/data";
          };
        };
```

The exclude-rot guard knows three trees, so it would not notice this one. `scripts/btrbk-data-gate.sh:37`:

```sh
EXCLUDE_SUBVOLS=(ai SteamLibrary gcs-staging)
```

Borg does exclude the tree (`platforms/nixos/system/backup.nix:117`, `"/data/models"`), and `modules/nixos/services/llama-chat.nix:175-178` is right about that. Nothing in the repository says that btrbk still snapshots it.

**Today the pool is safe by accident**: the EIO gate holds (`/data/.repair-done` is absent), so the send does not start, and `/mnt/pool/backups/data` is empty (last change 2026-09-11). Once the repair is done and the send resumes, it carries 128G of weights.

## Steps

- [ ] Make `/data/models` a nested subvolume with `scripts/migrate-data-exclude-subvols.sh`, while no llama-server holds a file under it (`llama-chat.service` runs from `/data/models/llm`).
- [ ] Add `models` to `EXCLUDE_SUBVOLS` (`scripts/btrbk-data-gate.sh:37`) and to the doctrine comments (`snapshots.nix:765-770`, the script header); extend `checks.btrbk-data-gate-fixture` and the `datagate` legs of `scripts/negative-test-lints.sh`.
- [ ] Say it in `modules/nixos/services/llama-chat.nix:175-178`: Borg excludes the tree, btrbk does until this lands.
- [ ] Delete the snapshots that still carry `models/`, or let the `14d 4w` retention expire them (`data.20261215T2330` holds the 11.5 GB of today's example).

Not checked: whether other trees under `/data` have the same gap.

## To verify

- `btrfs subvolume show /data/models` prints the subvolume.
- A fresh snapshot has no `models` entry: `ls /data/.snapshots/<new>/models` fails.
- The gate refuses a send while `/data/models` is a plain directory (fixture leg).
- Deleting a model file frees its space at once.

💘 Generated with Crush
