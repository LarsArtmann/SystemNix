# Offsite Borg (Hetzner StorageBox)

Third copy for 3-2-1: btrbk snapshots are same-disk, the HDD pool is
same-chassis — the StorageBox (BX11, 1 TB) is the offsite leg. Borg over SSH
port 23 (Hetzner's first-class Borg port), `repokey-blake2` encryption so the
provider sees only ciphertext. Decision rationale + protocol research:
`docs/research/hetzner-storagebox-borgbackup.md`.

**Status: live on evo-x2 since 2026-11-07; repository created by hand 2026-12-09 13:45; still zero archives on 2026-12-10 at 19:10.**
Three defects in series kept it at zero archives until 2026-12-10: the tripwire
path (203/EXEC, 11-07 to 11-15), the SSH key without its final newline (11-16 to
12-06), and the missing `backups/` directory on the StorageBox (12-06 to 12-09,
step 6). A fourth kept the first fire from finishing: the 2026-12-10 06:30 run
was the first to reach `create`, read for 9 h 55 min, and was stopped by hand at
16:25:37 without an archive, because borg crosses filesystem boundaries and two
mounts under `/home/lars` were not excluded (the Extra1 disk behind `~/mnt/extra1`
and `~/tmp`; see "Mounts under a backed-up path" under Notes). The fix is in tree
since 2026-12-10 17:55 and waits on a deploy. The timer was held from about 16:27
and released by the owner at 21:27:45: the next fire is 2026-12-11 06:30 on the
live unit, generation 1043, without the excludes unless a deploy lands before. Row in `docs/todo/storage.md`: "Offsite Borg: verify the first archive
at the 2026-12-10 06:30 fire (repository created by hand 2026-12-09)".

## What exists (2026-09-22)

| Piece      | Where                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| ---------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Module     | `platforms/nixos/system/backup.nix` (`services.offsite-borg`)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| Paths      | Owner-set 2026-11-04: `/etc` (host keys = sops-age DR bootstrap), `/home/lars`, `/mnt/pool/backups`, `/mnt/pool/services/{immich,paperless}` — `/data` dropped by owner decision (rebuildable-dominated; seed ~646 G raw)                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| Secrets    | `platforms/nixos/secrets/borg.yaml`: `borg_password` (REAL random value, generated at implementation), `borg_ssh_key` (dedicated ed25519, r2 after transcript-exposure rotation), `borg_known_hosts` (pinned `-p 23` keyscan, 2026-11-03), `borg_repo` (filled: `backups/evo-x2` on the BX11)                                                                                                                                                                                                                                                                                                                                                                                       |
| Job        | `services.borgbackup.jobs.hetzner` → `borgbackup-job-hetzner.service` + timer (06:30 daily, `Persistent`); `MemoryMax = "24G"` since 2027-01-02 (a running create measured VmPeak 15.0 GiB; the old 4G cap forced 13.3 GiB into zram)                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| Cache      | `/mnt/hot/borg/{cache,config}` (Samsung hot tier — multi-GB caches on `@` would be pinned pool-side by btrbk snapshots forever)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| Monitoring | `backup_healthy{backup="offsite-borg"}` marker in `/var/lib/borg-offsite/.last_success` → backup-coordination + the aggregate "All Backups Healthy" Gatus check; the shared loop also emits `backup_ever_succeeded{backup="offsite-borg"}` (MTIME≠0 gate — never-worked vs stale); job unit rides `ioTier.background` (BE/6 — nixpkgs' `idle` IO class starves on this box); enable-gated smoke: pre-deploy §13 + post-deploy §16; OnFailure → `notify-failure@` (DESKTOP leg) + registry `monitored` entry → `system_service_state_failed` metric → Gatus "Offsite Borg Job Service" → Discord (the Discord leg — corrected 2026-09-24: notify-failure@ alone never pages Discord) |
| Excludes   | Module exclude list is the single truth (29 entries: 27 from 2026-11-04, the two mount points under the home path from 2026-12-10) — `/data/{.snapshots,.Trash-1000,ai/models,ai/cache,ai/venv-anime-comic,models,SteamLibrary,cache,tmp-bench}`, `~/{projects,forks,worktrees,go,.cache,immich-temp,.local/share/Trash}`, pool btrfs receive mirrors (`backups/{root,data}`), `backups/restic-app-dumps`, forgejo-subvol, paperless `export/index/llm_index/trash/consume`, immich `thumbs/encoded-video`, and `~/tmp` and `~/mnt` (mount points; see "Mounts under a backed-up path")                                                                                             |

The passphrase in `borg.yaml` is a real random value. Copy a recovery copy of
it to whatever medium the owner picks (password manager / printed / split) —
**without the passphrase the offsite repo is unrecoverable once this host is
gone.** Read it with the Sops + Age one-liner (docs/agents/secrets.md); the
recovery-copy policy is still an open owner decision (`docs/todo/storage.md`).

## Go-live checklist (owner)

1. **Recovery copy**: ✅ DONE 2026-11-04 — `/root/borg-recovery/borg-offsite-password.txt`
   (root-only 0400, byte-verified vs sops, 64 chars) + paper sheet printed via
   the Canon MG2500 (job -59 completed; owner stores the paper off-machine).
   The first dead disk is the wrong moment to learn it was only in
   sops-on-that-disk.
2. **StorageBox**: enable SSH support (port 23) in the Hetzner console (Rex
   Robotics → Storage Box → "SSH-Support aktivieren" is usually already on).
3. **SSH key**: install this public key with the documented
   `install-ssh-key` command (one password-auth run; installs the key in
   BOTH formats and preserves existing keys):

   ```
   ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOHhHFX9RnkoEZonUcbpD4/UwiMvp5dk8SWGCmDsTKtv borg-offsite evo-x2 (Hetzner StorageBox port 23) rotated 2026-11-03 r2
   ```

   ```bash
   # <pubkey-file> = the line above; <pwfile> = 0600 file holding the box
   # password, shredded after — NEVER a password on a command line
   nix run nixpkgs#sshpass -- -f <pwfile> ssh -p 23 \
     uXXXXX@uXXXXX.your-storagebox.de install-ssh-key < <pubkey-file>
   ```

   **Never paste keys into the Hetzner console "SSH Keys" field**
   (live-proven 2026-11-04): StorageBoxes keep TWO key stores — port 22
   (SCP/SFTP) reads RFC4716 format, port 23 (Borg) reads one-line OpenSSH,
   and console pastes never reach the port-23 store. Failure signature:
   `Permission denied (publickey,password)` while `ssh -v` shows the right
   key offered and fingerprint-matched. Hetzner docs are a JS SPA — plain
   fetch returns empty; read via `https://r.jina.ai/<url>`. Verify with a
   key-only probe — remote command `ls` (the restricted shell has no
   `true`); quota via sftp `df -h`:

   ```bash
   ssh -p 23 -i <dedicated key> -o IdentitiesOnly=yes \
     -o StrictHostKeyChecking=yes -o UserKnownHostsFile=<pinned> \
     uXXXXX@uXXXXX.your-storagebox.de ls
   ```

   (2026-11-03 rotation: the pre-go-live key material was exposed in an
   agent transcript, so the pair was rotated twice before first use —
   nothing ever authenticated with any exposed copy.)

4. **Fill the sops placeholders** (`sops platforms/nixos/secrets/borg.yaml`,
   as your user with the Sops + Age one-liner from docs/agents/secrets.md):
   - `borg_repo`: `uXXXXX@uXXXXX.your-storagebox.de:backups/evo-x2`
   - `borg_known_hosts`: output of `ssh-keyscan -p 23 uXXXXX.your-storagebox.de`
     (pinning the host key = MITM fails loudly, github knownHosts doctrine).
5. **Enable + deploy**: flip `services.offsite-borg.enable = true`
   (`platforms/nixos/system/configuration.nix`) and `nix run .#deploy`.
   HARD GATE before arming any deploy automation: the seed-budget audit
   must be COMPLETE and green — `ls -A` (not `ls`) on every path root for
   dotdir traps + sudo legs for root-owned trees, summed against the
   ~800 G BX21 trigger (2026-11-04: automation armed before the audit
   finished missed `/data/.snapshots` = 13 T nominal). The go-live
   tripwire (`borg-offsite-golive-check` ExecStartPre) fails the run with
   instructions if any placeholder survived.
   TRIPWIRE PATH SHAPE: it is a `writeShellScript` single-file derivation,
   so the unit's ExecStartPre must interpolate the flat store file
   (`ExecStartPre = "${goliveCheck}"`). lib.getExe AND lib.getExe' append
   `/bin/<name>` onto a single-file drv, which 203/EXECs every start (the
   Nov 07-15 nine-night outage class; the `offsite-borg-positive-render`
   check asserts no `/bin/` infix on ExecStartPre).
6. **First run**: `systemctl start borgbackup-job-hetzner` (or wait for the
   06:30 timer). **The repository exists since 2026-12-09 13:45** (0 archives
   at that time): `borg init --encryption repokey-blake2 --make-parent-dirs`,
   run by hand as root with this job's settings, created `backups/` and
   `backups/evo-x2` on the StorageBox (its borg is 1.2.9). Before that, every
   fire from 12-06 to 12-09 stopped with `The parent path of the repo
   directory [/home/backups/evo-x2] does not exist.`: the job's script runs
   plain `borg init` (`extraInitArgs` empty), and borg creates the repository
   but never its parent (`Repository.create`). This checklist used to say
   "`doInit` creates the repo on first connect". For a new repository path,
   create it the same way before the first run:

   ```bash
   set -a; . /run/secrets/rendered/borg-env; set +a
   export BORG_PASSCOMMAND="cat /run/secrets/borg_password"
   export BORG_RSH="ssh -p 23 -i /run/secrets/borg_ssh_key -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=/run/secrets/borg_known_hosts"
   export BORG_CACHE_DIR=/mnt/hot/borg/cache BORG_CONFIG_DIR=/mnt/hot/borg/config
   borg init --encryption repokey-blake2 --make-parent-dirs
   ```

   The job itself carries `extraInitArgs = [ "--make-parent-dirs" ]` in tree
   since 2026-12-10 17:55 (daemon commits `b33c086d0`, `66f6e751e`; not deployed
   at 19:10): an eval-time pin guards the flag, and the `offsite-borg-init-parent`
   check runs the real job script against a missing parent. `borg version` is
   not a local version print: it opens the remote repository (`borg --version`
   is). The first archive seeds the whole irreplaceable set over WAN — hours,
   `TimeoutStartSec` is 2d. Watch `journalctl -u borgbackup-job-hetzner -f`.

   **Borg crosses filesystem boundaries.** Every mount point under a backed-up
   path joins the archive unless the exclude list covers it. The 2026-12-10
   first fire spent hours on an 8 TiB sparse Docker image behind `~/mnt/extra1`
   (a disk another session had mounted through apfs-fuse) and then began
   uploading that disk's models; `~/tmp` (610 G of scratch) was next. Since
   2026-12-10 the module excludes `~/tmp` and `~/mnt`, and its mount audit fails
   every evo-x2 build for a declared mount under a backed-up path that is
   neither excluded nor listed in `services.offsite-borg.crossedMounts`. A mount
   made by hand is declared nowhere: put it under `~/mnt`.
7. **Verify**: `borg list <repo>` shows `evo-x2-<timestamp>`;
   `/var/lib/borg-offsite/.last_success` exists; `backup_healthy{backup="offsite-borg"} 1`
   and `backup_ever_succeeded{backup="offsite-borg"} 1` in node_exporter
   textfiles; "All Backups Healthy" stays green; post-deploy §16 passes.
8. **Sizing**: borg prints "This archive: <size>" per run in the journal —
   that (plus `borg info`) is the irreplaceable-set measurement. If it
   approaches ~800 G, upgrade BX11 → BX21 (instant, same credentials) —
   tracked in `docs/todo/storage.md`.
9. **Restore drill**: run the timed restore drill against the real repo —
   `sudo bash scripts/borg-restore-drill.sh` — and record the timings in
   `docs/services/offsite-borg-restore.md` (full restore runbook).

## Operations

```bash
# Manual run
sudo systemctl start borgbackup-job-hetzner

# Ad-hoc borg against the repo (env comes from the rendered template)
set -x
export BORG_REPO=$(sudo cat /run/secrets/rendered/borg-env | grep -oP '(?<=BORG_REPO=).*')
export BORG_PASSCOMMAND="cat /run/secrets/borg_password"
export BORG_RSH="ssh -p 23 -i /run/secrets/borg_ssh_key -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=/run/secrets/borg_known_hosts"
sudo -E borg list
sudo -E borg info

# Failure-alert delivery proof (executable only once the leg is enabled —
# the units do not exist while dormant). Two legs:
#   1. Desktop leg: the OnFailure template instance fires its critical
#      notify-send (or journal logger headless).
#   2. Discord leg: the job unit's state metric + the "Offsite Borg Job
#      Service" / "All Backups Healthy" Gatus checks.
systemctl cat borgbackup-job-hetzner | grep -i onFailure
#   → OnFailure=notify-failure@borgbackup-job-hetzner.service
sudo systemctl start notify-failure@borgbackup-job-hetzner.service
sudo journalctl -u notify-failure@borgbackup-job-hetzner -n 5   # desktop leg delivered
grep -H 'backup_healthy{backup="offsite-borg"}' /var/lib/node_exporter/textfile_collector/*.prom
grep -c 'Offsite Borg Job Service' /etc/gatus-config.yaml 2>/dev/null || \
  journalctl -u gatus -n 200 | grep -m1 'Offsite Borg Job Service'   # Discord leg wired

# Stale repo lock after a WAN drop / killed run (full recipe:
# docs/services/offsite-borg-restore.md "Stale lock"):
pgrep -af borg    # MUST be empty (or only unrelated borg) before break-lock
sudo -E borg break-lock   # with the env block above sourced

# Stale lock of the LOCAL cache (the job names it lock.exclusive): borg
# cannot take that one over by itself. Recipe under "Notes / gotchas",
# the bullet "A lock of the local cache that borg never takes over".

# Single-file restore (full restore runbook: docs/services/offsite-borg-restore.md)
sudo -E borg extract ::evo-x2-<timestamp> home/lars/path/to/file

# What a running seed is reading (the job runs as root, so /proc needs sudo).
# borg keeps one directory fd per level of the path it is in: read the deepest.
pgrep -af 'borg-wrapped create' | scripts/redact-argv.sh
sudo ls -l /proc/<borg pid>/fd
sudo cat /proc/<ssh pid>/io        # wchar = bytes sent to the StorageBox

# Hold a run, and the next fire. A stopped oneshot is booked as
# Result=signal and fires the failure toast and the Gatus alert: announce it.
sudo systemctl stop borgbackup-job-hetzner.service
sudo systemctl stop borgbackup-job-hetzner.timer   # back at the next boot
sudo systemctl start borgbackup-job-hetzner.timer  # release the hold
```

(Root-only paths: the sops secrets render 0400 root because the job runs as
root; run ad-hoc borg under `sudo -E` with the env above.)

## Notes / gotchas

- **A lock of the local cache that borg never takes over (`Failed to create/acquire the lock /mnt/hot/borg/cache/<id>/lock.exclusive (timeout)`, then `A repository already exists` and exit 2 in five seconds).** Found on 2026-12-22: every night from 2026-12-13 to 12-22 ended this way, after a run that started on 2026-12-12 at 06:30:00 was interrupted at 06:31:24 during its cache commit (what interrupted it is not known: no deploy log of that hour, no boot evidence, and the journal of that time is gone). Why borg did not heal it: a lock names its holder by `BORG_HOST_ID`, or by the FQDN and python's `uuid.getnode()` when that is unset; under the unit's PATH python finds no command that lists interfaces and returns a random MAC address for every process (measured 2026-12-22: three calls under the unit's PATH gave three addresses, and the lock named a fourth, `b7:ad:b9:ba:42:58`, held by a pid that is dead), so the old holder reads as another host, and borg treats the lock of another host as held. Since generation 1081 (switched 2026-12-22 22:26) the job sets `BORG_HOST_ID` to the host name, the restore drill sets the same name, and `offsite-borg-positive-render` refuses a job without it. From that generation on, borg's own source takes over a lock whose holder is this host id and whose pid is dead (`locking.py`, read, not exercised on this host); a lock of an older run needs the repair by hand that follows. The repair, in this order: read the roster (`sudo cat /mnt/hot/borg/cache/<id>/lock.roster`), prove its pid dead (`test -d /proc/<pid>`) and that no borg runs (`pgrep -x borg`), move `lock.exclusive` and `lock.roster` out of the cache directory (the ones of 2026-12-12 are kept under `/mnt/hot/borg/stale-locks/2026-12-22-run-of-12-12/` for the owner to delete), then prove the lock free with borg's own class rather than with the job: a Python snippet that adds the site directories named in the shebang wrapper (`grep -o "'/nix/store/[^']*'" …-borgbackup-1.4.5/bin/.borg-wrapped`) and runs `Lock(<cache dir> + "/lock", timeout=2, sleep=0.2).acquire()` and `release()` under the interpreter of that wrapper's first line; `Lock(...)` alone takes nothing, `acquire()` does. Done at 17:57 on 2026-12-22: the probe ended `LockTimeout` before the move and `acquired and released` after it. `txn.active` of the interrupted run stays where it is (borg moves it aside at its next commit). The first real run after the repair is the timer's, at 06:30 on 2026-12-23: read `journalctl -u borgbackup-job-hetzner.service --since 06:29` after it.

- **Why the placeholder repo lives in the unit, not sops only**: the nixpkgs
  job needs a static `repo`; the rendered `BORG_REPO` from the
  `borg-env` EnvironmentFile overrides it at runtime (systemd semantics).
  The placeholder is remote-shaped so the unit gets remote handling (no
  local-path mount wiring).
- **`StrictHostKeyChecking=yes` + placeholder known_hosts** = fail-closed:
  the job cannot connect anywhere until the host key is pinned. That is
  deliberate (no TOFU on a backup channel).
- **Do not point `BORG_CACHE_DIR` back at `~/.cache/borg`** (nixpkgs
  default): the cache is multi-GB and `@` snapshots pin deleted bytes
  pool-side forever (emergency-reserve pinning doctrine).
- **Retention** (`daily=7, weekly=4, monthly=6`) is the blueprint default;
  the final policy is still an owner decision (`docs/todo/storage.md`).
- **Immich path is live** (`/mnt/pool/services/immich`: library 11 G +
  upload 1.2 G + database-backup 1.7 G + backups 0.9 G per the 2026-11-04
  sudo sizing pass; `thumbs`/`encoded-video` excluded as regenerable) —
  photo growth rides this job with zero config churn; re-check the ~800 G
  BX21 sizing trigger as the library grows.
- **Deploy-gate §13/§16 behavior (what SKIP/FAIL means)**: both gates run the
  shared lib `scripts/lib/offsite-borg-smoke.sh` (fixture:
  `scripts/test-offsite-borg-smoke.sh`, 21 branches; flake check
  `offsite-borg-smoke-selftest`). While dormant, both SKIP ("not deployed") —
  §13 via the eval classifier (`ob_classify_eval_error` SKIPs ONLY the
  disabled eval shape; any OTHER eval failure FAILs LOUD with raw stderr, so
  a daemon hiccup or real config error never reads as "disabled" — BY
  DESIGN). §16 SKIPs on an absent unit file. On the go-live deploy itself,
  §13 exercises its PASS branch (to-be-deployed config) and §16 its PASS
  branch (deployed unit: tripwire executable, `.last_success` marker,
  env-file line, backups.prom row, `IOSchedulingClass=best-effort` /
  `IOSchedulingPriority=6`). The drill's `/run/secrets`-based block
  additionally requires `services.offsite-borg.enable = true` first — while
  dormant the drill runs only on out-of-band credentials (`--local` /
  recovery copy). Known residual: §16's absent-unit SKIP does not yet
  consult the enable flag (queued in `docs/todo/storage.md`).
- **Mounts under a backed-up path** (2026-12-10): borg crosses filesystem
  boundaries, so a mount there joins the archive unless it is excluded. The
  first fire read an 8 TiB sparse Docker image behind `~/mnt/extra1`, a
  FileVault APFS volume that another session had mounted read-only through
  apfs-fuse to copy it to the pool (`docs/agents/storage.md`; that reader
  returns zeros for a failed read, so nothing copied from it can be trusted).
  It then began uploading that disk's models at about 2 MB/s, with `~/tmp`
  (610 G of agent scratch on the Samsung) next. `~/tmp` and `~/mnt` are
  excluded since 2026-12-10, and the module's mount audit fails the
  evaluation for a declared mount under a backed-up path that is neither
  excluded nor listed in `services.offsite-borg.crossedMounts`. A mount under
  an excluded parent passes. Checks: `offsite-borg-mount-audit` and the
  evo-x2 side of `offsite-borg-positive-render`.
- **A killed run keeps the repository lock for minutes** (measured
  2026-12-10): after `systemctl stop` at 16:25:37, `borg list` still failed
  at 16:30:47 (`Failed to create/acquire the lock … lock.exclusive (timeout)`)
  and returned rc 0 at 16:37:54. Until it clears, the job script reads the
  failed `borg list` as "no repository" and runs `borg init`, which borg
  1.4.5 refuses on an existing repository ("A repository already exists"):
  a failed fire, not a damaged one. After a crash, wait, or run
  `borg break-lock` as above, before you start the job by hand.
- **Warnings fail the job before rename/prune/compact unless `failOnWarnings = false` (2027-01-02):** the 06:30 fire ran 8 h 41 m (414.1 GB read, 309.7 GB written, 12.9 GB swap peak) and `borg create` exited 1 on three `file changed while we backed it up` warnings (crm `ledger.db` + `-wal`, `.file-renamer/logs/watcher.log`). nixpkgs' borgbackup module defaults `failOnWarnings = true`, so the script stopped after create: the archive stayed `evo-x2-…failed`, `prune`/`compact` never ran and `.last_success` stayed old (OnFailure alerted). `platforms/nixos/system/backup.nix` now sets `failOnWarnings = false` (in tree 2027-01-02, deploy pending); after the next deploy a fire with a changed-file warning logs `ignoring warning return value 1`, renames the archive and runs prune/compact. A `.failed` archive is never the night's good archive; check `rename`/`prune` in the unit journal.
- **The older `borg-repository` (2025-05-03) on the same StorageBox is not
  ours and stays.** KEEP (owner 2026-11-04, said again 2026-12-10). Its
  writer is unknown; `pihole/` and `pvc-*` were kept in the same ruling.
