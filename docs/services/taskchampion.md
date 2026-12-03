# taskchampion (Taskwarrior sync server)

**Service:** `services.taskchampion-config` — `modules/nixos/services/taskchampion.nix` (thin wrapper over nixpkgs `services.taskchampion-sync-server`). Port 10222 (`lib/ports.nix`), loopback. URL: `tasks.<domain>` — a **hand-written** `protectedVHost` in `caddy.nix` (NO registry entry; the vHost + Gatus check are hand-wired there and in `gatus-config.nix`). DNS `tasks`.

Sync endpoint for Taskwarrior clients (`task sync` against the taskchampion protocol).

## What it serves

| Route    | Auth                       | What                                     |
| -------- | -------------------------- | ---------------------------------------- |
| sync API | forward-auth / open LAN    | Taskwarrior task sync (binary protocol)  |
| `:10222` | Gatus TCP probe (loopback) | "TaskChampion Sync" check (connect-only) |

## Ops

- **Snapshots** — `snapshot.versions = 100; snapshot.days = 14` (nixpkgs option): the server keeps sync history for point-in-time recovery; clients can roll back operations.
- **Unit limits** — deliberately tight StartLimit (3/60s): the sync server is small (`harden{}` + serviceDefaults, no custom MemoryMax — upstream defaults hold); rapid restarts indicate a data problem, not a flaky boot.
- **Auth model** — the server itself has no auth; EXTERNAL access is gated by the protected vHost only. LAN is open.
- **Encryption secret** — `sync.encryption_secret` is CLIENT-side only (the server stores ciphertext and holds no key). It is a random 64-hex value in sops (`platforms/nixos/secrets/taskwarrior.yaml`, key `taskchampion_sync_encryption_secret`), rendered by sops-nix as the taskrc fragment `/run/secrets/taskwarrior-sync-config` (`lars:users` 0400) and pulled in through an `include` line that `platforms/common/programs/taskwarrior.nix` emits on NixOS, so the value never lands in the world-readable store copy of `taskrc`. Rotated 2026-12-03: until then it was a hash of a string committed to this public repo, so the old value must be treated as public (the server held 0 clients / 0 versions at rotation, so nothing encrypted with it existed). Every non-NixOS client (macOS, Android) needs this same value; read it with `task show sync.encryption_secret` on evo-x2 and enter it on the client by hand, never into a repo file, doc, or commit. Rotation = `sops set` the key + deploy; every client must be updated before its next sync.
- **Adding it to monitoring surfaces** — because there is no registry entry, any new tile/check/vHost change is a hand-edit in `caddy.nix` + `gatus-config.nix` (the registry-era pattern would fold it in via `services.integration.taskchampion` — optional cleanup, not required).

## Restore (verified 2026-11-17)

The state dir `/var/lib/taskchampion-sync-server/` (one 24 KB SQLite file, `taskchampion-sync-server.sqlite3`, tables `clients` + `versions`, WAL mode) rides the **root subvol backup fabric** — no dedicated dump leg, and none is warranted at this size class:

1. **Nightly btrbk `@` snapshot** (`platforms/nixos/system/snapshots.nix`, root instance, 23:00): local `/mnt/btrfs-root/.snapshots/@.*` (2d min / 3d preserve) + incremental send to `/mnt/pool/backups/root` with **forever retention** (`target_preserve_min = "all"`; 96 received snapshots live as of 2026-11-17). Restore = `btrfs send/receive` or snapshot-mount the wanted `@.<date>` and copy the state dir back.
2. **Crash-consistency** — the SQLite file is in WAL mode; a snapshot instant equals a power-cut instant, and SQLite replays the WAL on next open. Integrity probe (`PRAGMA integrity_check`) clean on the live file 2026-11-17.
3. **Client replicas** — every Taskwarrior client holds a full task-DB replica; the server is re-initializable from any client (`task sync init` → sync). This is the protocol-level safety net and covers clean-install/walked-away recovery even beyond snapshot history.
4. The in-app `snapshot.versions/days` option is sync-history retention, NOT a backup — do not confuse it with the restore path above.

## Related

- [oauth2-proxy.md](./oauth2-proxy.md) — the forward-auth layer gating external access
- Taskwarrior client (NixOS): `programs.taskwarrior` (home-manager, `platforms/common/programs/taskwarrior.nix`) writes `~/.config/task/home-manager-taskrc` with `sync.server.url=https://tasks.<domain>` and a per-machine `sync.server.client_id`; the encryption secret comes from the included sops fragment (see "Auth model"). `task sync` is the only command needed. macOS gets the same taskrc minus the secret include (no sops on darwin): set `sync.encryption_secret` there by hand before the first sync.
