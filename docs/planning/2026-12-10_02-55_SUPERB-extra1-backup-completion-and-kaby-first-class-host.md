# SUPERB plan: finish the Extra1 backup and make `kaby` a first-class host

**Status report of the session this plan follows:** `docs/status/2026-12-10_01-12_extra1-apfs-to-pool-tooling-zero-bytes-copied-kaby-host-status.md`
**Created:** 2026-12-10 02:55 CET **Plan version:** 1 (this file)
**EXECUTING (instance crush-2026-12-10-0329, 2026-12-10 03:36 CET, HEAD `7151bb8a4`):** executing (see AGENTS.md plan-execution tombstone)
**EXECUTING (close-out, instance crush pid 440749 / session 657c9809, 2026-12-12 04:47 CET, HEAD `19ef07a5f` when written, corrected 05:15):** the plan's close-out is in progress and NOT closed; state is in `docs/status/2026-12-12_05-04_extra1-kaby-status-install-image-pointer-not-visible-when-booted-twin-executor-false-alarm-self-review.md`. The line that stood here from 04:47 to 05:15 claimed two lineages of one session had split the work: that was wrong, one session ran everything, see that report's section d.
**EXECUTING (disk wiped and system installed, instance crush session 9f85b07f, 2026-12-16 13:42 CET, HEAD `3a61216`):** the Extra1 NVMe was wiped on evo-x2 on 2026-12-16 (08:45 to 09:49), after the owner's go and their ruling that the three renamed entries were the ones they cared about, so the 16 remaining all-zero files of §1.2 point 3 went with the disk. Done: B29 and B31, by the second install path of the runbook (`nixos-install --root` from evo-x2, the toplevel of HEAD `70f90f2` with `efi.canTouchEfiVariables` forced false, generation 1, systemd-boot at the fallback path too), and the Qwen4 Q5_K_M model (44.55 GB, every file proven by sha256) lies on the disk's root, as the owner asked on 2026-12-16. B28 is not needed for this disk. Still open from this table: B30, the first boot on the box; the disk is powered off and waits for the owner to move it into the PC. Runbook: `docs/services/kaby.md` "Install from evo-x2"; the edits are in `1e37c69` and `3a61216`.
**Owner rulings (2026-12-11 00:45, all three answered):** §G.1 `root/docker` + `root/go-cache` are not part of the backup. §G.2 `192.168.1.152` + `kaby.home.lan` confirmed; crush is full evo-x2 parity (NUR + Home Manager + `crush-config` + sops). §G.3 offsite Borg: not now, the offsite pool holds 1 TB; yes once it is enlarged. The APFS disk: deal with the 3 unreadable entries, then wipe it for kaby's boot and root drive.

---

## 1. Context: what exists, what is proven, what is not

### 1.1 The backup (the outcome that matters)

| Fact         | Value                                                                                                                                                                    | How it is known                |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------ |
| Source       | Crucial P3 Plus 2 TB (`CT2000P3PSSD8`) over a Realtek RTL9210B USB bridge, `/dev/sde2`                                                                                   | `lsblk`, `udevadm`, `smartctl` |
| Filesystem   | APFS, ONE volume `Extra1`, **FileVault yes**, 348.16 GB consumed, **zero snapshots**                                                                                     | `apfsutil /dev/sde2`           |
| Health       | SMART PASSED, 0 % used, 423 h, 0 media errors                                                                                                                            | `smartctl -A -H`               |
| Mount        | `~/mnt/extra1`, `fuse ro`, root-only (no `allow_other`)                                                                                                                  | `findmnt`                      |
| Real content | `root/` with `AI` 113.86 GB, `backups` 197.82 GB, `paid-engagements` 3.22 GB, `go-cache` 0.44 GB, **`docker` 8.2 TB logical in 11 SPARSE files**, macOS metadata dirs ~0 | `find -printf '%s'` sums       |
| Destination  | `/mnt/pool/archive/extra1-2026-12-09` (btrfs RAID1, 11 TB free), plain files, `lars:users`                                                                               | `df`, `ls -ld`                 |
| Copy state   | **RUNNING** since 02:51:36 as `extra1-copy.service`: `rsync -a --sparse --chown=lars:users --chmod=D755,Fu+rw`, 7 excludes, `EXTRA1_VERIFY=1`                            | `systemctl is-active`, journal |
| Tooling      | `~/.cache/kaby/extra1-copy.sh` — **not in the repo** (this exact loss happened once already: the 2026-12-09 `~/.cache/timemachine-copy/` vanished)                       | status report §d               |

### 1.2 What "done" means (the definition this plan verifies against)

1. The copy finished with rsync's own verdict recorded (`Number of files`, `total size`).
2. The path+size comparison says every source entry arrived (`✓ every source entry exists on the pool with the same size`).
3. The all-zero report is **empty or explained** (each hit checked on the Mac — only the Mac can tell a failed read from an empty file).
4. The checksum pass (`EXTRA1_VERIFY=1`) prints `✓ checksum pass: every file identical on both sides`.
5. The volume is unmounted and no FUSE process is left behind.
6. The numbers are written into the runbook: file count, bytes, duration, excludes, zero list.

NOT in scope for "done": offsite Borg coverage, the disk's fate, kaby installation (all owner-gated).

### 1.3 `kaby` state

Eval-green and build-green: `nixosConfigurations.kaby` (installed), `kaby-iso` (1.6 GiB image, verified `/etc/kaby-flake` + EFI), desktop variant (nvidia `legacy_580` 580.196.07 modules for linux-6.18.67, greetd, tuigreet, niri), AI variant (`llama-kaby.service` renders as designed). Lints green (deadnix, statix, no NIL finding for kaby). **Missing: crush, a real toolset, a static IP, a `home.lan` record, a deploy wrapper, monitoring — and it has never booted.**

---

## 2. Pareto: what actually moves the needle

### 2.1 The 1 % that delivers 51 %

**Read the three verdicts of the running copy.** The data is already moving; the copy needs no more design. One command pair — `sudo grep -av 'xfr#' <log> | tail` and `systemctl is-active` — decides whether the household's Mac data is safe or not. Everything else in this plan is either insurance or a different project.

### 2.2 The 4 % that delivers 64 %

1. **Do not interrupt the copy** (no edits to the running script, no unmount, no `rsync` rerun in parallel — a second writer corrupts partial files).
2. **Read the comparison verdict** and act on a non-empty diff before anything is deleted anywhere.
3. **Read the zero-file list** and hand every hit to the owner for a Mac-side check.
4. **Read the checksum verdict** at the end; that is the only line that proves content equality rather than metadata equality.

### 2.3 The 20 % that delivers 80 %

1. **Preserve the tooling in the repo** (it is the only artefact that turned a wrong premise into a working procedure, and it lives in `~/.cache`).
2. **kaby: crush + a usable toolset** (the owner's explicit complaint: "bit worried you go too minimal").
3. **kaby: a deterministic address** (`192.168.1.152/24` + `kaby.home.lan` on both resolvers) — a server without a name is not a server.
4. **kaby: a deploy wrapper** so this host is not the one place where the repo's "never raw `nixos-rebuild`" rule is broken.
5. **Write the new traps into AGENTS.md** (`apfs-fuse` reports `st_blocks = 0`; `systemd-run` units get almost no PATH; sparse APFS images vs a dense copy).

### 2.4 The remaining 20 % to reach 100 %

kaby install + first boot, the desktop/AI postures proven on hardware, monitoring/tile/registry, sops + host key, the offsite answer, a manifest mode for durable re-verification, throughput measurement, docs hygiene (status README, TODO harvest, annotating the 2026-12-09 report's wrong premise), fixture cleanup, and the two unrelated red checks.

---

## 3. Task table A — units of 30 to 100 minutes

Sorted by impact (what it protects) × customer value (what the owner can use), effort as a tiebreaker.

| ID  | Task                                                                                                                                                                                                      | Impact                                   | Effort                      | Owner value                               | Depends on      |
| --- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------- | --------------------------- | ----------------------------------------- | --------------- |
| A1  | **Finish and verify the Extra1 copy**: watch to completion, read the three verdicts, resolve a diff/zero hit if one appears, record the numbers                                                           | Critical                                 | 60-100 min (mostly waiting) | The whole reason for the session          | copy running    |
| A2  | **Productize the copy tool**: `scripts/extra1-apfs-copy.sh` + `nix run .#apfs-copy` + shellcheck + a selftest that reuses today's six fixture cases                                                       | High (prevents the 2026-12-09 tool loss) | 60-90 min                   | Repeatable backup of any APFS disk        | —               |
| A3  | **kaby toolset + crush**: crush package, 15-20 CLI tools, fish shell, then the config/credential decision from §G.2                                                                                       | High                                     | 45-75 min                   | A server the owner can actually work on   | §G.2            |
| A4  | **kaby deterministic network**: NM keyfile profile (192.168.1.152/24, gw .1, DNS .53), single-source host record in `dns-local.nix`, `kaby.home.lan` on evo-x2 **and** rpi3, proven by `dig` against both | High                                     | 45-60 min                   | Addressability                            | §G.2            |
| A5  | **kaby deploy wrapper** `scripts/kaby-deploy.sh` + app (rpi3 shape: build locally, copy closure, switch, probe)                                                                                           | Medium-high                              | 45-60 min                   | One-command deploys; repo rule compliance | A4              |
| A6  | **Install kaby and prove the first boot** from the ISO (labels, `nixos-install --flake /etc/kaby-flake#kaby`), record it in the runbook                                                                   | Critical for kaby                        | 60-100 min                  | The actual machine                        | physical access |
| A7  | **kaby observability**: node_exporter with a LAN-scoped firewall accept, Gatus checks, PapDashboard tile, integration entry; re-derive the doc counts                                                     | Medium                                   | 60-90 min                   | Fleet visibility                          | A6              |
| A8  | **Unmount + close the backup round**: `sudo umount`, prove no FUSE process, write the copy's numbers into `docs/agents/storage.md`, decide the disk's fate                                                | Medium-high                              | 30-45 min                   | A closed loop                             | A1              |
| A9  | **Docs hygiene**: `docs/status/README.md` row, harvest §f into `docs/todo/storage.md` + `docs/todo/services.md`, annotate the 2026-12-09 report's Time-Machine premise inline                             | Medium                                   | 30-45 min                   | Findability, no split brain               | —               |
| A10 | **Triage the two unrelated red checks**: `nix-import-lint` NIL005 on `platforms/nixos/rpi3/default.nix:346/351` (`secrets/netbird-rpi3.yaml` dangling) and `doc-counts` (gatus 343 vs 344)                | Medium                                   | 30-60 min                   | Green gates for everyone                  | —               |
| A11 | **AI posture on kaby**: soak the IQ2_XS quant on real hardware, measure decode tok/s + RSS, decide CUDA-6.1 vs Vulkan or close as "not worth it"                                                          | Medium                                   | 30-60 min (after install)   | Usable AI box                             | A6              |
| A12 | **Offsite Borg coverage** for the archive copy if §G.3 says yes (`paths += /mnt/pool/archive/extra1-2026-12-09`), then prove the first fire                                                               | Medium                                   | 30-60 min                   | Third copy, off-site                      | §G.3            |

## 4. Task table B — units of at most 12 minutes

All of A1-A12 decomposed. Same ordering logic; each row is one sitting.

| ID  | Parent | Task (≤12 min)                                                                                                          | Type         |
| --- | ------ | ----------------------------------------------------------------------------------------------------------------------- | ------------ |
| B01 | A1     | `systemctl is-active extra1-copy` and record the throughput; estimate the ETA from bytes-so-far                         | check        |
| B02 | A1     | Fix the log-check one-liner: `grep -av 'xfr#'` (progress lines flood a terminal and cost a lost reading)                | tooling      |
| B03 | A1     | At the end of the copy phase: read rsync's `Number of files` / `total size` block from the log                          | check        |
| B04 | A1     | Read the list-comparison verdict line; if it says "differ", dump both lists to a file before doing anything else        | check        |
| B05 | A1     | Read the zero-file report; copy every path into the runbook with its size                                               | check        |
| B06 | A1     | Wait for the checksum pass; read `verify-*.txt`; empty = PASS                                                           | check        |
| B07 | A1     | Record: duration, files, bytes, excludes, zero count, verdicts — one table into `docs/agents/storage.md`                | docs         |
| B08 | A2     | `shellcheck -s bash ~/.cache/kaby/extra1-copy.sh`; fix every finding                                                    | code         |
| B09 | A2     | Move the script into `scripts/extra1-apfs-copy.sh` (new file; the running unit keeps reading the old path)              | code         |
| B10 | A2     | Add an app wrapper in `flake/parts/apps.nix` (`mkApp`, runtimeInputs: coreutils, findutils, gnugrep, rsync, util-linux) | code         |
| B11 | A2     | Extract today's six fixture cases into `scripts/test-extra1-copy.sh` and wire a `checks.*` selftest                     | test         |
| B12 | A2     | Re-run the selftest from a clean tree and record the verdict in the commit message                                      | test         |
| B13 | A2     | Change `~/.cache/kaby/extra1-copy.sh` into a one-line pointer that execs the repo script (kill the split-brain copy)    | code         |
| B14 | A3     | Decide crush's source (nixpkgs `pkgs.crush` 0.104.0 vs NUR, which evo-x2/rpi3 use) per §G.2                             | decision     |
| B15 | A3     | Add the package list to `platforms/nixos/kaby/default.nix` with a one-line justification per group                      | code         |
| B16 | A3     | Enable fish + set `lars`' shell; keep bash as the root shell                                                            | code         |
| B17 | A3     | If §G.2 says parity: add Home Manager + `crush-config` input + sops; else document "no config, no keys" explicitly      | code/docs    |
| B18 | A3     | Eval + build the desktop-free posture again; confirm no new warnings                                                    | verify       |
| B19 | A4     | Add `kabyIP` + `hostRecords` to `platforms/common/dns-local.nix` (single source of truth)                               | code         |
| B20 | A4     | Consume `hostRecords` in `platforms/nixos/system/dns-blocker-config.nix` (evo-x2)                                       | code         |
| B21 | A4     | Mirror it in `platforms/nixos/rpi3/default.nix` so failover answers identically                                         | code         |
| B22 | A4     | Add the NM keyfile profile to `platforms/nixos/kaby/default.nix` (method manual, address1 + gateway, dns)               | code         |
| B23 | A4     | Eval kaby + evo-x2 + rpi3-dns; run the DNS tests if any assert record sets                                              | verify       |
| B24 | A4     | After deploy: `dig kaby.home.lan @192.168.1.53` and `@192.168.1.151` must both answer 192.168.1.152                     | verify       |
| B25 | A5     | Copy the rpi3 deploy shape; strip the dnsblockd probes; target from `networking.local.kabyIP`                           | code         |
| B26 | A5     | Add the `deploy-kaby` app + usage text; shellcheck                                                                      | code         |
| B27 | A5     | Dry-run against the box once installed; record the exit code + triage output                                            | verify       |
| B28 | A6     | Build a fresh ISO after A3/A4 land; verify `/etc/kaby-flake` still resolves                                             | build        |
| B29 | A6     | Partition/label on the target (2 labels), mount, `nixos-install --no-root-password`                                     | install      |
| B30 | A6     | First boot: prove `kaby.local`, `192.168.1.152`, SSH as `lars` and `root`, `passwd lars`                                | verify       |
| B31 | A6     | Record the install in the runbook (date, generation, disk model, labels)                                                | docs         |
| B32 | A7     | node_exporter + LAN-scoped `nixos-fw` accept, mirroring the Pi's pattern                                                | code         |
| B33 | A7     | Gatus checks (SSH/health/freshness) + re-derive the endpoint count into the doc stamp                                   | code/docs    |
| B34 | A7     | PapDashboard tile + icon from the pinned pack; keep the coverage assertion green                                        | code         |
| B35 | A7     | Integration registry entry if anything but SSH is exposed                                                               | code         |
| B36 | A8     | `sudo umount /home/lars/mnt/extra1`; prove `pgrep -af apfs-fuse` is empty                                               | check        |
| B37 | A8     | Decide (and write down) keep-as-second-copy vs wipe; if wipe, never before B06 passes                                   | decision     |
| B38 | A9     | Add the report row to `docs/status/README.md` after checking the cadence limit                                          | docs         |
| B39 | A9     | Harvest §f into `docs/todo/storage.md` and `docs/todo/services.md` with `**Source:**` pointers                          | docs         |
| B40 | A9     | ANNOTATE the 2026-12-09 00:14 report inline: "not a Time Machine volume — zero snapshots" + link here                   | docs         |
| B41 | A10    | Reproduce NIL005 locally; if the file is genuinely missing, decide: create the sops file or drop the reference          | triage       |
| B42 | A10    | Re-derive the gatus endpoint count and either stamp it or revert the stray endpoint                                     | triage       |
| B43 | A11    | Copy IQ2_XS to kaby, enable `kaby.ai.enable`, deploy, `curl /v1/models`                                                 | install      |
| B44 | A11    | Measure decode tok/s and RSS on a 500-token generation; write the numbers into the runbook                              | measure      |
| B45 | A11    | Close or re-open the CUDA/Vulkan decision row with the measurement                                                      | decision     |
| B46 | A12    | If yes: add the path to `offsite-borg.paths`, deploy, prove the first archive                                           | code         |
| B47 | A12    | If no: write the decision into the runbook and the TODO row so it stops being asked                                     | docs         |
| B48 | ALL    | Add the three new traps to AGENTS.md (apfs `st_blocks=0`, `systemd-run` PATH, sparse-vs-dense)                          | docs         |
| B49 | ALL    | Trash the `/var/tmp/extra1-fixture*` dirs (including the 8 GiB sparse file) and verify                                  | cleanup      |
| B50 | ALL    | Final `git status` + commit + push; confirm the daemon did not sweep another session's files into the commit            | housekeeping |

## 5. Execution graph

```mermaid
flowchart TD
  subgraph BACKUP["Track 1 - Extra1 backup (critical path, already running)"]
    C1[copy running<br/>extra1-copy.service] --> C2[rsync stats<br/>files + bytes]
    C2 --> C3{list compare}
    C3 -->|clean| C4{zero-file report}
    C3 -->|diff| C3x[STOP: dump both lists,<br/>do not delete anything]
    C4 -->|empty| C5{checksum pass}
    C4 -->|hits| C4x[owner checks each on the Mac]
    C5 -->|clean| C6[record numbers in storage.md]
    C5 -->|diff| C5x[re-copy those files,<br/>report which]
    C6 --> C7[unmount + verify no FUSE]
    C4x --> C5
  end

  subgraph TOOL["Track 2 - keep the tooling (protects track 1's repeatability)"]
    T1[shellcheck] --> T2[scripts/extra1-apfs-copy.sh]
    T2 --> T3[app: nix run .#apfs-copy]
    T3 --> T4[selftest: 6 fixture cases]
    T4 --> T5[~/.cache copy becomes a pointer]
  end

  subgraph KABY["Track 3 - kaby becomes a real host"]
    K1[crush + toolset] --> K2[eval + build]
    K3[static IP + kaby.home.lan<br/>both resolvers] --> K4[eval 3 hosts + dig proof]
    K2 --> K5[deploy wrapper]
    K4 --> K5
    K5 --> K6[install from ISO + first boot]
    K6 --> K7[monitoring + tile + registry]
    K6 --> K8[AI soak: IQ2_XS on hardware]
  end

  subgraph DOCS["Track 4 - truth in the repo"]
    D1[status README row] --> D2[TODO harvest]
    D2 --> D3[annotate 2026-12-09 report]
    D3 --> D4[AGENTS.md: 3 new traps]
    D4 --> D5[commit + push]
  end

  C6 --> D5
  T5 --> D5
  K8 --> D5
```

## 6. Verification commands (copy-paste)

```bash
# copy progress without the progress-line flood
sudo du -sh --apparent-size /mnt/pool/archive/extra1-2026-12-09
systemctl is-active extra1-copy.service
sudo grep -av 'xfr#' "$(ls -t ~/.cache/kaby/extra1-copy-*.log | head -1)" | tail -20

# the three verdicts, in order
sudo grep -a 'every source entry' "$LOG"
sudo grep -a 'all-zero' "$LOG"
cat "$(ls -t ~/.cache/kaby/verify-*.txt | head -1)"   # empty file = PASS

# kaby post-change gates
nix eval --raw .#nixosConfigurations.kaby.config.system.build.toplevel.drvPath
nix eval --raw .#nixosConfigurations.rpi3-dns.config.system.build.toplevel.drvPath
dig +short kaby.home.lan @192.168.1.53
dig +short kaby.home.lan @192.168.1.151

# repo gates
nix build --no-link .#checks.x86_64-linux.nix-import-lint
nix build --no-link .#checks.x86_64-linux.doc-counts
nix fmt -- scripts/extra1-apfs-copy.sh scripts/test-extra1-copy.sh
```

## 7. Non-goals (explicitly not doing in this plan)

- Wiping, reformatting or repartitioning the APFS disk (owner decision, and only after B06/B07 pass).
- Copying `root/docker` unless §G.1 says so (8.2 TB of sparse image; separate run with `--sparse`).
- Making `kaby` a service host (vHosts, Caddy, OIDC) — it is a standalone server.
- Touching evo-x2's service catalogue or the archive tier's snapshot policy.
- Fixing the daemon commit `b033f52df` that batched my 9 kaby files with 3 foreign `scripts/*` files (retroactive splitting is not possible; recorded here instead).

## 8. Known traps this plan encodes

1. **A running bash script is read incrementally** — never edit `~/.cache/kaby/extra1-copy.sh` while `extra1-copy.service` runs (repo lesson, 2026-11-05). New work goes to the repo path (B09).
2. **`du` is useless on apfs-fuse** (`st_blocks = 0`): use `find -printf '%s'` sums.
3. **Sparse APFS files report full logical size**: 11 Docker files claim 8.2 TB on a 348 GB volume; a dense copy would fill the pool.
4. **`systemd-run` units inherit almost no PATH**: a script that calls `date`/`find` must export its own.
5. **`rsync --chmod` emits `E95 Operation not supported` on symlinks** — noise, not a failure; do not treat it as one.
6. **The reader returns zeros on a failed read and says nothing**: an all-zero file is a suspicion, and only the Mac can settle it.

## 9. §G — the three owner questions this plan is blocked on

1. **`root/docker`** (11 files, 8.2 TB logical, sparse, rebuildable): leave out (default) or copy in a separate `--sparse` run?
2. **kaby shape**: `192.168.1.152` + `kaby.home.lan` right? And crush as the plain nixpkgs package, or full evo-x2 parity (NUR + Home Manager + `crush-config` + sops API keys, which needs an age recipient for kaby)?
3. **After verification**: does the ~348 GB archive copy join offsite Borg (1 TB BX11 budget, first fire 06:30), and does the APFS disk stay as a second copy or get wiped?

**Rulings (owner, 2026-12-11 00:45, answers to the 21:06 report's §g):**

1. `root/docker` and `root/go-cache`: **not part of the backup.** B47 for A2's docker half: written into the runbook and the todo row, no further run.
2. `192.168.1.152` is kaby's address ("sounds fine"). crush: **evo-x2 parity** (B17 takes the parity branch).
3. Offsite Borg: **no for now**, the offsite pool has 1 TB in total; **yes as soon as it is enlarged** (A12 waits on that, library row in `docs/todo/storage.md`). The APFS disk: **deal with the 3 unreadable entries, then wipe it for kaby's boot and root drive** (B37 decided; the wipe happens at the kaby install, after the Mac-side check of the 20 all-zero files and the rescue).
