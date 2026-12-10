# Extra1 backup mid-run + `kaby` plan execution started: full status

**Date:** 2026-12-10 05:30 CET (re-pinned 05:42), boot `9d597963`, evo-x2
**Session span of this report:** 2026-12-10 03:24 (resume after the SUPERB plan) → 05:42. The earlier part of the night (disk analysis, tooling, the `kaby` host) is in [the 01:12 report](./2026-12-10_01-12_extra1-apfs-to-pool-tooling-zero-bytes-copied-kaby-host-status.md).
**Plan under execution:** [2026-12-10 02:55 SUPERB plan](../planning/2026-12-10_02-55_SUPERB-extra1-backup-completion-and-kaby-first-class-host.md), tombstone `EXECUTING` since 03:36.
**State in one line:** the copy is **54 % on the pool and healthy as far as it goes, but it will stop as a FAILURE before any of its three verdicts**, **three source files could not be read by the Linux APFS reader** (not in the archive), the copy tool was **rewritten and its new selftest is committed RED** (33 failing assertions, cause known), and **none of the twelve plan tasks is closed** — nothing on `kaby` moved.

## Scope line

**Verified in this pass (command → result):**

| Fact | How it was verified (command, time) |
| ---- | ----------------------------------- |
| Copy unit state | `systemctl is-active extra1-copy.service` → `active`; `ExecMainStartTimestamp=Thu 2026-12-10 02:51:36 CET` (03:24, 05:17) |
| Bytes on the pool | `sudo du -sh --apparent-size /mnt/pool/archive/extra1-2026-12-09` → `93G` (03:29), `147G` (04:37), `169G` (05:17), `169G` (05:24) |
| Source mount | `findmnt -n -o SOURCE,TARGET,FSTYPE,OPTIONS /home/lars/mnt/extra1` → `/dev/sde2 … fuse ro,nosuid,nodev,relatime,user_id=0,group_id=0` (05:17) |
| Copy log | `sudo grep -av 'xfr#' ~/.cache/kaby/extra1-copy-20261210-025136.log` (05:17, 05:24): `file has vanished` ×3, `rsync: [generator] failed to set permissions … Operation not supported (95)` ×1081, zero verdict lines |
| Shape of the three vanished paths | python census over the three log lines (05:35), no names printed: basenames of 52 / 55 / 50 bytes, each with 1 / 1 / 3 code points outside the Basic Multilingual Plane |
| Rewritten copy script, production path | one manual fixture run at 05:08 (`EXTRA1_FIXTURE=1`, two files): rc=0, all three verdict lines present |
| Copy script, lint | `shellcheck -x` 0.11.0 on the pre-rewrite file (03:37, rc=0) and on the rewritten pair (05:19): no finding in `scripts/extra1-apfs-copy.sh`; 23 info findings in `scripts/test-extra1-copy.sh` |
| New selftest, as committed | `bash scripts/test-extra1-copy.sh` at HEAD `4918aa619` (05:19): rc=1, **70 ok / 33 FAIL** |
| Cause of the selftest's red | single-case diagnostic run with `EXTRA1_SELFTEST_KEEP=1` (05:24): `rsync: [sender] opendir "…/names/src/private-dir" failed: Permission denied (13)` → `rsync error: … (code 23)` → `✗ rsync failed (a rerun is safe: it only moves differing files)` |
| Plan tombstone | `git show HEAD:docs/planning/2026-12-10_02-55_…md` lines 5–6 → `**EXECUTING (instance crush-2026-12-10-0329, 2026-12-10 03:36 CET, HEAD 7151bb8a4):**` |

**Commit this report describes:** `git rev-parse --short HEAD` → **`044528a83`** (05:42:47). HEAD moved at least six times during this pass (other sessions are committing; their files were not touched).

**NOT verified here:**

- **How the running unit ends.** It was still `active` at 05:42. "It exits non-zero before its verdicts" is derived from rsync's documented exit codes and the running script's `rsync … || die` line, not observed.
- **Whether the reader fails on the three paths deterministically.** A root `stat` on the first vanished path did not return within ~6 minutes while the copy stream ran; the probe was killed (job `0C3`). Unproven.
- **The number of unreadable files.** Three is the count at 54 %; the remaining copy can add more.
- **The three copy verdicts** (entry list, all-zero report, checksum pass): not produced by this run at all (see d.1).
- **The selftest's remaining 32 assertions after the fixture bug is fixed**: not re-run (ordered stop).
- `nix fmt` on the two rewritten/new scripts: not run. `nix flake check`: not run. The selftest is not wired as a flake check.
- Everything about `kaby` (evals, ISO, desktop and AI builds) is **remembered from the 01:12 report, not re-run** in this pass.
- The two unrelated red checks (`nix-import-lint` NIL005 on `platforms/nixos/rpi3/default.nix`, `doc-counts` 343 vs 344): not triaged.
- Whether `192.168.1.152` is free on the LAN: not probed.
- The throughput estimate rests on four `du` samples on a loaded box, not on rsync's own counters.

## Self-review: what I forgot, what was worse than it had to be, what to improve

**Forgotten**

1. **I planned the close-out of a 3-hour copy without asking how its script behaves when rsync exits non-zero on the real reader.** The script stops at rsync's exit (`|| die`), so a single unreadable file or a single unsettable attribute costs all three verdicts. I had the evidence in the log for hours: 1081 `Operation not supported (95)` lines, and I had filed them as "noise".
2. **The fixture modelled the real disk for a root reader, but the selftest runs unprivileged.** `chmod 600` on a fixture directory makes `opendir` fail for the user who owns it (search needs the execute bit), so every copying leg of the new selftest died with rsync code 23 before its first assertion about a verdict.
3. **I wrote ten test cases and ran the first one only after all ten existed.** One case first would have shown the fixture bug in a minute.
4. **The new test file went into the shared tree half-finished**, and the auto-commit daemon committed it three times (`5ed05940a`, `2ac8fb0b3`, `4918aa619`), so HEAD now holds a red suite under a `chore: auto-commit` message.
5. Two sed slips on the same expression: `[[:space:]]` in a pattern is a character class, not the literal text of the script line; `$)` needed escaping. The anchor mutation still matches nothing.
6. The script's log is appended to (`tee -a`), and my first harness reused one log file per case, so assertions about "the last run" read the previous run's lines (fixed before the commit).
7. `192.168.1.152` went into the plan as kaby's address without a probe of the LAN.
8. The runbook (`docs/agents/storage.md`) and the plan still describe the old script: no exit codes, `EXTRA1_DEV` (now `EXTRA1_FIXTURE`), no verify-only mode.

**Worse than it had to be**

- Every tool call on this box costs minutes while the copy runs (one `du` took 3 minutes); I issued several serial calls where one batch would have done.
- My own pathspec commit for the plan tombstone lost the race against the daemon (rc=1, `nothing to commit`); the marker is on disk and in history, but under a heuristic message.

**To improve**

- A backup tool must separate "could not copy everything" from "stop here": collect rsync's error lines into a list, continue to the verdicts, and say so in the exit code.
- A preflight that counts the names the reader is known to fail on (code points outside the Basic Multilingual Plane) BEFORE the multi-hour copy, so a Mac-side rescue can run in parallel.
- Unprivileged fixtures must be built from what an unprivileged reader can read; the root-only shapes belong in a root-run leg or in a mutation.

## a) Fully done

| # | Item | Evidence |
| - | ---- | -------- |
| 1 | Plan tombstone written and committed | `**EXECUTING (…03:36 CET, HEAD 7151bb8a4):**` in the plan header; in history via daemon commit `2a72e50df` |
| 2 | Session-start probe run | `bash scripts/session-start-probe.sh` 03:29: 3 of 8 workflows green (5 red, all known), 3583 open rows (2457 ready), 17 failed units (none of them mine), pool budget spent today 0 |
| 3 | Foreign commits attributed, not touched | `c0da02a85`, `7151bb8a4`, `5b001d8a3`, `f2c7423ef` hold other sessions' files (parca plan, AGENTS.md, immich, reports) |
| 4 | Log-reading one-liner that does not flood (plan B02) | `sudo grep -av 'xfr#' <log> \| grep -av 'failed to set permissions'` |
| 5 | Research for plan A3–A5 finished | read: `scripts/rpi3-deploy.sh`, `flake/parts/apps.nix` (`mkApp`, `mkSdImageApp`, `deploy-rpi3`), `platforms/common/dns-local.nix`, both `localRecords` consumers, `platforms/nixos/rpi3/default.nix`, `flake/parts/checks/selftests.nix`, the kaby module pair. Findings in b.5 |
| 6 | Copy script rewritten (shellcheck-clean, production path proven once) | `scripts/extra1-apfs-copy.sh`: exit codes 0 / 1 / 2, `EXTRA1_FIXTURE`, `EXTRA1_OWNER`, `EXTRA1_VERIFY_ONLY`, pid in the run id, `script:` log line, checksum-list path logged, `main \| tee` pipeline instead of `exec > >(tee …)`, source checks before the root check. Manual fixture run 05:08 rc=0. Committed by the daemon (heuristic message) |
| 7 | Copy still alive and the source untouched | unit `active` at 05:42; mount `ro`; 169 GB on the pool |

## b) Partially done

| # | Item | Works now | Open | Blocker | Effort |
| - | ---- | --------- | ---- | ------- | ------ |
| 1 | **Extra1 copy (plan A1)** | 169 GB of ~315 GB on `/mnt/pool/archive/extra1-2026-12-09` as `lars:users`; 22 GB in the last 40 minutes (≈9 MB/s, down from ≈13 MB/s) → copy phase ends around 10:00 if the rate holds | the unit's end, the entry list, the all-zero report, the checksum pass, the numbers in the runbook, the unmount | time; the unit will end in a failure by itself (d.1) | M, mostly waiting |
| 2 | **`scripts/extra1-apfs-copy.sh` v2** | production path rc=0 on a fixture; no shellcheck finding | not yet used for real; `nix fmt` not run; no resilience against rsync's partial-exit codes (it inherits the `\|\| die`); runbook not updated | selftest must go green first | S |
| 3 | **`scripts/test-extra1-copy.sh`** (plan B11) | harness works: 10 cases, 5 mutations, 1 control, single-case mode, keep-the-work-directory knob; 70 assertions pass | **33 fail.** Known: the fixture directory's mode (fix: `chmod 700`), the anchor mutation's sed expression, shellcheck SC2329 ×21 and SC2016 ×2 (info class; SC2329 fails a `writeShellApplication` build) | none — an hour of work | S |
| 4 | **Plan execution** | B02 done; B01 in progress | 0 of 12 tasks closed; A2 is 2 of 6 steps | d.1 changes A1 | — |
| 5 | **kaby A3–A5 (design only, nothing written)** | decisions made from the code read: (i) one source for named hosts = `hostRecords` in `platforms/common/dns-local.nix`, consumed by both `localRecords` blocks (evo-x2 `dns-blocker-config.nix`, `platforms/nixos/rpi3/default.nix`) and by kaby's own static profile; (ii) the static address belongs to the installed profile only, the ISO stays on DHCP; (iii) crush on kaby = the fleet's package (`pkgs.nur.repos.charmbracelet.crush`), telemetry off through the environment, no credentials in the repo; (iv) do NOT copy the Pi's `crush-update-providers` timer: it runs as root and updates root's provider cache, not `lars`'s | all of it: toolset, fish, NM keyfile profile, deploy wrapper, app, evals, builds | owner ruling on address and crush shape (g.2) | M per task |

## c) Not started

| Plan item | What is planned | Why not | Still wanted? |
| -------- | --------------- | ------- | ------------- |
| A2 B10 | `nix run .#apfs-copy` (self-elevating wrapper that execs the repo script; forwards `EXTRA1_*`) | selftest first | yes |
| A2 B12 | selftest re-run from a clean tree | — | yes |
| A2 B13 | `~/.cache/kaby/extra1-copy.sh` → pointer to the repo script | **forbidden while the unit runs** (bash reads a script incrementally) | yes |
| A3 | kaby: crush + toolset + fish | owner ruling g.2 | yes, the owner asked for it |
| A4 | kaby: static address + `kaby.home.lan` on both resolvers | owner ruling g.2; `.152` unprobed | yes |
| A5 | `scripts/kaby-deploy.sh` + `deploy-kaby` app | after A4 | yes |
| A6, A7, A11 | install, monitoring, AI soak | need the machine at the desk | yes, later |
| A8 | unmount, no FUSE process left, numbers into the runbook, disk fate | copy still running | yes |
| A9 | status README row (this report and the 01:12 report have none), TODO harvest, annotate the 2026-12-09 00:14 report's Time-Machine premise | ordered stop | yes |
| A10 | NIL005 and `doc-counts` red checks | unrelated to the copy | yes |
| A12 | offsite Borg for the archive copy | owner ruling (plan §G.3) | open |
| B48 | AGENTS.md traps | the list grew (e.1, e.2) | yes |
| B49 | trash the fixture directories (`/var/tmp/extra1-fixture*`, `~/.cache/kaby/selftest-debug`, kept `/tmp/extra1-copy-selftest.UrbVcb`) | — | yes |
| B50 | commit + push | **nothing pushed since `24f0f262b`; at least 12 daemon commits are unpushed** | yes |

## d) Totally fucked up

**d.1 The running copy will end as a failure, and none of its three verdicts will be produced. Severity: high for the process, none for the data on the disk (read-only mount).**

- **What:** the running script (`~/.cache/kaby/extra1-copy.sh`, the pre-rewrite version) runs `rsync … || die "rsync failed (a rerun is safe…)"`. The entry-list comparison, the all-zero scan and the checksum pass (`EXTRA1_VERIFY=1`) all come AFTER that line.
- **Why it will trip, two independent reasons:**
  1. three `file has vanished: "…"` lines in the log. rsync exits 24 when source files disappear between listing and transfer.
  2. 1081 `rsync: [generator] failed to set permissions on "…" … Operation not supported (95)` lines. They come from `--chmod` meeting a symlink on the FUSE mount; rsync counts a failed `chmod` as a transfer error and exits 23.
- **Not observed:** the unit was still `active` at 05:42. The exit code and the final line are predicted from rsync's documented codes.
- **Correction of an earlier claim:** the 01:12 report and the plan's trap 5 call the (95) lines "noise, not a failure". That is true for the copied bytes and wrong for the exit code.
- **What is safe:** every file rsync did transfer was verified by rsync's own transfer checksum; the pool copy can be completed and verified later; the source disk is mounted read-only and untouched.
- **What is missing:** the three verdicts, and a run that ends with a status a human can read from systemd (`systemd-run --collect` removes the unit when it ends; the log file is the only record).

**d.2 Three source files could not be read by the Linux reader. Severity: medium — the archive is incomplete, and "not Time Machine, so no snapshot to fall back on" means the disk is the only copy of those files.**

- **Evidence:** `file has vanished` ×3 in the copy log at 54 %.
- **Shape (census 05:35, names withheld):** two under `root/backups/2026-03-31-downloads-or-bin/` (a Notes export: one name without extension, one `.md`), one under `root/backups/2026-04-05/` (`.jpg`). All three basenames carry code points outside the Basic Multilingual Plane (emoji), 1 / 1 / 3 of them; 52 / 55 / 50 bytes long; valid UTF-8; none ends with a space. **3 of 3 — a pattern, not a proven cause.** No vanished path without such a code point has been seen so far.
- **Root cause: not established.** Candidates: the reader (`apfs-fuse`, 2023-03-12) cannot open names with such code points; a normalisation mismatch between the directory listing and the lookup; or a flaky read. The `stat` probe that would tell did not answer within ~6 minutes and was killed.
- **More can follow:** the copy is at 54 % and the rest of `root/backups` (198 GB, 336k files, the bulk of the tree) is still ahead.
- **Mitigation available:** only the Mac can read the disk with certainty. The list is at `~/.cache/kaby/vanished-paths.txt` (3 lines now; re-extract at the end).

**d.3 A red selftest is committed in HEAD, and the repo script is no longer the script that runs. Severity: low today (nothing gates on either), high if ignored.**

- `scripts/test-extra1-copy.sh` at `044528a83`: rc=1, 70 ok / 33 FAIL. Root cause known (fixture directory mode), two harness defects open (anchor mutation, shellcheck directives).
- `scripts/extra1-apfs-copy.sh` at HEAD differs in behaviour from the running copy: exit codes, knobs, log format.
- Three heuristic commits (`5ed05940a`, `2ac8fb0b3`, `4918aa619`) carry this work; the commit messages say "auto-commit".
- **Trap inside the red:** while the fixture bug exists, every copying leg fails for that bug alone, so **none of the five mutation results means anything yet** (four "fail as they must" for the wrong reason, one "changed nothing"), and the comment-only control fails too.

**d.4 The plan's A1 (B03–B07) cannot be satisfied as written.** Those steps read verdict lines that this run will never write. The plan needs an addendum before anyone follows it.

**d.5 My stat probe hung on the reader.** A root `stat` of one vanished path did not return within ~6 minutes. Killed; no process left (`pgrep` count 0). Whether the reader blocks on such names, or was simply queued behind the copy stream, is unknown.

**Noticed in passing (not touched):** the Pi's `crush-update-providers` timer runs `crush update-providers` as root (`platforms/nixos/rpi3/default.nix:380-406`), which updates root's provider cache while the person who uses crush is `lars`.

## e) What we should improve

| # | Pattern that is suboptimal | Impact | Fix |
| - | -------------------------- | ------ | --- |
| 1 | A copy script that stops at rsync's exit | one unreadable file costs every verdict of a 3-hour run | map rsync 23/24 to "continue": write rsync's error lines to `failed-<run>.txt`, run the verdicts, exit 2 |
| 2 | No preflight for the names the reader is known to fail on | unreadable files surface hours in, one log line each | before the copy: list source names with code points outside the Basic Multilingual Plane, try to open each (bounded), print count + paths |
| 3 | A long one-shot under `systemd-run --collect` | the exit status is gone when the unit ends | log the exit code from inside the script, or run it with `RemainAfterExit=yes` |
| 4 | Test files authored in the shared tree | the daemon commits them red within minutes | bring a new test to its first green run in one batch, or author it in a detached worktree |
| 5 | `chmod` on symlinks on a FUSE mount | 1081 error lines that bury the three lines that matter | keep `--chmod` (the copy needs it), filter the known (95) class out of the displayed log and count it instead |
| 6 | Verdicts written only into a log | "is the backup good?" needs a human grep | have the script write a one-line summary file (`result-<run>.txt`: files, bytes, verdicts, exit code) next to the archive |
| 7 | Runbook and plan describing the previous script | the next reader follows steps that no longer match | update both in the same change as the script (f.5, f.6) |

## f) Next tasks (ranked by impact; 36 items)

Impact: C critical, H high, M medium, L low. Effort: S < 30 min, M 30 min–2 h, L > 2 h.

| # | Task | Impact | Effort | Category |
| - | ---- | ------ | ------ | -------- |
| 1 | When `extra1-copy.service` has ended: read its last lines and exit status from the journal (`journalctl -u extra1-copy.service`), confirm d.1 | C | S | Bug |
| 2 | Run the repo script with `EXTRA1_VERIFY_ONLY=1 EXTRA1_VERIFY=1` as root (it copies nothing): entry-list diff naming every missing file, all-zero report, checksum pass | C | M | Quality |
| 3 | Read the all-zero report; hand every hit to the owner for a Mac-side check | C | S | Bug |
| 4 | Hand the owner the vanished list (`~/.cache/kaby/vanished-paths.txt`, re-extracted at the end); rescue those files from the Mac if wanted (g.3) | C | S | Bug |
| 5 | Fix the selftest: fixture directory `chmod 700`, the anchor mutation's sed expression, `# shellcheck disable=SC2329` on the dynamically called functions and SC2016 on the two sed strings; run to green | H | S | Quality |
| 6 | Make the copy script survive rsync 23/24 (e.1) + a test leg with an unreadable source entry | H | M | Bug |
| 7 | Wire `checks.x86_64-linux.extra1-copy-selftest` in `flake/parts/checks/selftests.nix` (rsync, findutils, gnugrep, diffutils, util-linux, coreutils, bash on PATH); build it with `nix build --no-link` | H | S | Quality |
| 8 | Add the non-BMP name preflight to the copy script (e.2), pinned by a test leg | H | M | Feature |
| 9 | Update `docs/agents/storage.md`: exit codes, `EXTRA1_FIXTURE`/`EXTRA1_OWNER`/`EXTRA1_VERIFY_ONLY`, the verify-only closing step, the vanished-file class, (95) lines and the exit code, the result line | H | S | Documentation |
| 10 | Plan addendum: A1 redefined (verify-only run after the unit), B13 pointer, B48 traps | H | S | Documentation |
| 11 | kaby toolset + crush + fish (A3), with the owner's ruling from g.2 | H | M | Feature |
| 12 | kaby: `hostRecords` in `dns-local.nix` as the single source, both resolvers, kaby's static NM profile on the installed profile only (A4) | H | M | Feature |
| 13 | Probe whether `192.168.1.152` answers on the LAN before it is configured anywhere | H | S | Quality |
| 14 | `scripts/kaby-deploy.sh` + `deploy-kaby` app in the Pi's shape (A5); shellcheck; usage text | M | M | Feature |
| 15 | Unmount the volume, prove `pgrep -af apfs-fuse` is empty (A8/B36) — only after f.2 | H | S | Cleanup |
| 16 | Write the copy's numbers into the runbook (files, bytes, duration, excludes, zero list, vanished list) (A8/B07) | H | S | Documentation |
| 17 | `nix run .#apfs-copy` wrapper (self-elevating, forwards `EXTRA1_*`) + `nix fmt -- scripts/extra1-apfs-copy.sh scripts/test-extra1-copy.sh` | M | S | Feature |
| 18 | Replace `~/.cache/kaby/extra1-copy.sh` with a pointer to the repo script (B13), after the unit has ended | M | S | Cleanup |
| 19 | AGENTS.md traps: `apfs-fuse` reports `st_blocks = 0`; `systemd-run` units get no PATH; sparse versus dense; rsync's partial-exit codes stop a ` \|\| die` script before its verdicts; unprivileged fixtures cannot read what only root can (B48) | H | S | Documentation |
| 20 | Push: at least 12 daemon commits are unpushed (B50) | M | S | Cleanup |
| 21 | Re-message or annotate the heuristic commits that carry real work (the plan tombstone, the copy script rewrite) where HEAD allows an amend | M | S | Cleanup |
| 22 | Add this report and the 01:12 report to the "Live reports" table in `docs/status/README.md` (check the cadence limit first) | M | S | Documentation |
| 23 | Harvest f.1–f.20 into `TODO_LIST.md` and the matching domain libraries with `**Source:**` pointers | M | S | Documentation |
| 24 | Annotate the 2026-12-09 00:14 report inline: the volume is not a Time Machine target (zero snapshots) (A9/B40) | M | S | Documentation |
| 25 | Result summary file per run (e.6) | M | S | Feature |
| 26 | Triage `nix-import-lint` NIL005 on `platforms/nixos/rpi3/default.nix:346,351` (A10/B41) | M | S | Bug |
| 27 | Triage `doc-counts` (gatus 343 vs 344) (A10/B42) | M | S | Bug |
| 28 | Trash: `/var/tmp/extra1-fixture*` (one holds an 8 GiB sparse file), `~/.cache/kaby/selftest-debug`, `/tmp/extra1-copy-selftest.UrbVcb`, the two `selftest-*.out` files (B49) | L | S | Cleanup |
| 29 | Trash `~/.cache/kaby/vanished-paths.txt` and `~/.cache/kaby/stat-err.txt` once the rescue is done (they hold private paths) | M | S | Cleanup |
| 30 | Queue a row for the Pi's root-run `crush-update-providers` timer in `docs/todo/services.md` (d, noticed) | L | S | Documentation |
| 31 | Rebuild the kaby ISO after A3/A4 land; verify `/etc/kaby-flake` still resolves (B28) | M | S | Feature |
| 32 | kaby observability: node_exporter, Gatus checks, dashboard tile, registry entry (A7) — after install | M | M | Feature |
| 33 | kaby AI posture on hardware (A11) — after install | M | M | Feature |
| 34 | Offsite Borg for the archive copy, or a written no (A12, plan §G.3) | M | S | Decision |
| 35 | Disk fate: second copy or wipe — never before f.2 passes (A8/B37) | M | S | Decision |
| 36 | `root/docker`: leave out, or a separate `--sparse` run (plan §G.1, g.1) | L | M | Decision |

**Harvest note:** f.1–f.36 are **deliberately not harvested in this pass** — the owner ordered a stop right after this report, and the TODO gate's intake rules (pairing, at most 3 new rows a session, the open-row ratchet) deserve their own pass. f.23 is that pass.

## g) Questions I cannot answer myself

**g.1 `root/docker`** — 11 Docker Desktop disk images, 8.2 TB logical on a 348 GB volume, excluded from the copy as "rebuildable". In or out? I cannot see what the images contain from here (they are sparse files I excluded on purpose, and a dense copy would overflow the pool). If out: the archive has no Docker data at all.

**g.2 kaby's shape** — two decisions in one:
- Address: `192.168.1.152/24`, gateway `.1`, resolvers `.53` and `.151`, name `kaby.home.lan` on both resolvers? I can probe that `.152` is free, but whether it sits inside the router's DHCP pool is yours to say.
- crush: the plain package (crush runs, telemetry stays off, you enter the provider key once in its TUI on the box, no config and no credentials in the repo), or full parity with evo-x2 (Home Manager + `crush-config` + sops, which needs a kaby host key and therefore cannot exist before the first boot)?

**g.3 The unreadable files** — the Linux reader has failed on every name so far that carries an emoji code point (3 of 3 at 54 %). Are the paths in d.2 worth a copy made on the Mac (a Notes export from 2026-03-31 and a picture archive from 2026-04-05), or are they junk to write off? I cannot judge their value, and I cannot read them.

## Harvest log (2026-12-10 21:25, appended by the thread's third session; the body above is unchanged)

Where every §f item of this report is tracked. Row names refer to the rows the third report minted (`2026-12-10_21-06_extra1-archive-verified-459630-entries-339gb-three-unreadable-copy-tool-green-kaby-dns-record-in-tree-nm-boot-race-found-a3-a5-unwritten-status-self-review.md`); "plan" is `docs/planning/2026-12-10_02-55_SUPERB-extra1-backup-completion-and-kaby-first-class-host.md`.

| Items | State | Tracked where |
| ----- | ----- | ------------- |
| 1 | DONE: unit ended 07:41:06, rsync exit 23 | third report §a1 |
| 2 | DONE for the entry list and the zero scan (run 2); the checksum pass ran in run 1 under an older script; one verify-only run WITH the checksum pass under the tree script is still open | plan B06 |
| 3, 4 | OPEN, owner hands | rows "Extra1 archive: check the 20 all-zero files on the Mac" and "Extra1 archive: rescue the 3 unreadable entries on the Mac" (`docs/todo/storage.md`) |
| 5, 6, 7, 8 | DONE: selftest 131 ok / 0 FAIL / 9 mutations, script survives rsync 23 and 24, flake check green, non-BMP preflight | third report §a3 |
| 9, 16 | OPEN | plan B07 |
| 10 | OPEN | plan A9 (plan addendum) |
| 11 | OPEN | plan A3 |
| 12 | DNS half DONE in tree (not deployed); static profile OPEN with a corrected design | plan B22 + queue row "kaby static address: stop NetworkManager's default wired profile" (`docs/todo/services.md`) |
| 13 | DONE: 192.168.1.152 did not answer, ARP incomplete | third report scope |
| 14 | OPEN | plan A5 |
| 15 | OPEN: the disk is still mounted | plan B36 |
| 17 | DONE: app `apfs-copy` built | third report §a3 |
| 18 | OPEN | plan B13 |
| 19 | OPEN: listed in the third report's appendix A, not yet in AGENTS.md | plan B48 |
| 20 | DONE by the daemon: 1 commit ahead of origin at 20:45 | — |
| 21 | NOT HARVESTED on purpose: re-messaging heuristic commits by amend is unsafe while other sessions commit onto the same line (AGENTS.md daemon-race rule) | this row |
| 22 | DONE: one addendum in `docs/status/README.md` names all three reports of the thread | third report |
| 23 | DONE: this log, the harvest log in the 01:12 report, and the third report's rows | — |
| 24 | OPEN | plan B40 |
| 25 | PARTLY: the log's verdict lines and one list file per verdict exist; no separate summary file | tool follow-up (see 01:12 harvest log, NOT HARVESTED row) |
| 26, 27 | OPEN | plan A10 |
| 28, 29 | OPEN: the private path lists are still in `~/.cache/kaby` | plan B49 |
| 30 | OPEN, not minted: the queue's ratchet cap is exceeded (+27), so this session minted one row only. Carry it into the next harvest | third report §f.34 |
| 31, 32, 33 | OPEN | plan B28, A7, A11 |
| 34, 35, 36 | OPEN, owner decisions | rows "…join offsite Borg…" and "…`root/docker`…" (`docs/todo/storage.md`) |
