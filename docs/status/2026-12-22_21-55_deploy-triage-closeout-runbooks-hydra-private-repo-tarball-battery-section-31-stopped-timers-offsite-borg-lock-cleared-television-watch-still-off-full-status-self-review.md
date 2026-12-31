# The triage of the deploy log of 2026-12-19 is closed out: three runbook sections are written, the red Hydra evaluation is a private repository fetched as a tarball, the battery gets a section for timers stopped by hand, the lock that failed the offsite Borg job for ten nights is cleared; the television's hook watch is still off and its reshape is not deployed

**Written:** 2026-12-22 21:55 CET. **Session:** the follow-ups of the triage of the `DEPLOY_FORCE_PRESSURE=2 nix run .#deploy` of 2026-12-19 23:35 to 23:49 (reports of 2026-12-21 04:01 and 06:34), continued from 2026-12-21 17:03 to 2026-12-22 21:55, cut seven times for length. **Describes `8d7d34af8`** and this commit. Closeout: what the session closed, what it found on the way, and what it leaves to its owner.

## Scope line

**Verified for this report** (command and result):

- `git log --name-only 9d1d2b242..HEAD`: the change of this stretch is in the tree since `10d87007c` (20:41), a sweep of the auto-commit daemon under its heuristic message, made without the hook; the same commit carries five files of the television session.
- The committed copies against the proven worktree copies (`git show HEAD:<file> | cmp - <worktree>/<file>`): equal for `docs/services/offsite-borg.md`, `flake/parts/checks/selftests.nix`, `platforms/nixos/system/backup.nix`, `scripts/borg-restore-drill.sh`, `scripts/lib/wanted-timers-probe.sh`, `scripts/post-deploy-check.sh`, `scripts/test-post-deploy-wanted-timers.sh`; `AGENTS.md` moved on (its two hunks are in: `grep -c '§31'` 2, `BORG_HOST_ID` 1); both CHANGELOG entries are in (`grep -c`, 2).
- What the hook would have run, run by hand afterwards in a clean worktree of `50140facb`: `shellcheck --severity=warning` on the four scripts rc 0; `gitleaks git --redact --log-opts="10d87007c^..10d87007c"` rc 0; `nix build --no-link` rc 0 for `doc-counts`, `post-deploy-wanted-timers-selftest`, `offsite-borg-positive-render`, `borg-restore-drill-fixture`, `post-deploy-journal-reads-selftest`. `nix-import-lint` (the tree check) rc 1 on three dangling references that are not this session's (section c). `nix flake check --no-build --all-systems` there: rc 0, `all checks passed!` (550 derivations evaluated, 21:19 to 21:43).
- The README's Gatus stamp: `doc-counts` was red from the evening ("README gatus endpoints asserts 365, eval truth is 366") and refused every commit that runs the walk. My first fix changed the prose count, "(365 health checks)", which the check does not read: it reads the recorded result of the command the line carries. Another session's sweep re-stamped that result at 21:18 (`e9f90109a`, 366) without naming the check. This commit names it: the endpoint names evaluated at `961f66f5a`, the commit of the 365 stamp, and at `50140facb` differ by exactly one, `Infrastructure / Backup Freshness: journal-documents`.
- The offsite Borg job, read on 2026-12-22: `journalctl -u borgbackup-job-hetzner.service` kept two runs, 2026-12-21 and 2026-12-22 at 06:30:00, both ending at 06:30:05 in `Failed to create/acquire the lock /mnt/hot/borg/cache/<id>/lock.exclusive (timeout)`, `A repository already exists`, `status=2/INVALIDARGUMENT`. `lock.roster` named one holder (`evo-x2.home.lan@<a MAC address>`), pid 1187719, dead, with `lock.exclusive/` and `txn.active/` of 2026-12-12 06:31. Under the unit's PATH python's `uuid.getnode()` gave a different random address in each of three calls; borg 1.4.5 names a host `fqdn@uuid.getnode()` when `BORG_HOST_ID` is unset and treats a lock of another host as held.
- The repair: a probe calling borg's `Lock(path, timeout=2).acquire()` under borg's interpreter ended `LockTimeout` before; `lock.exclusive` and `lock.roster` were moved to `/mnt/hot/borg/stale-locks/2026-12-22-run-of-12-12/` at 17:57; the same probe ended `acquired and released`, rc 0.
- §31: `bash scripts/post-deploy-check.sh --section-31-only` on evo-x2 at 12:19 printed one WARN, `timer television-hook.timer - inactive since Tue 2026-12-22 07:21:41 CET (stopped by hand: /run/current-system/sw/bin/systemctl stop television-hook.timer)`, and nothing else; `bash scripts/test-post-deploy-wanted-timers.sh`: all expectations held.
- Three vHosts of the first report, read at 18:27 through `openssl s_client` on 192.168.1.150: `inboxclean.home.lan` 404 on `/`, `cvagent.home.lan` 500 on `/`, `inbox.home.lan` no first line in 12 s.

## Addendum (2026-12-23 01:15 CET): both changes are live

Re-pinned before the end of the session, as the guide asks of every "not deployed" claim. Generation 1081 (profile `system-1081-link` written 2026-12-22 22:26:31 and equal to `/run/current-system`; the deploy of 21:56:43, exit code 3 after 2518 s) carries both changes. Eleven minutes after this report was written, the live system answered:

- **§31 ran in that deploy's battery** and printed `PASS wanted timers - 187 timer(s) the generation wants are active (1 inactive by design)` (`/var/log/systemnix-deploys/2026-12-22_21-56-43.log`, line 1027). By hand at 01:06, `--section-31-only`: the same line, `PASS: 1 FAIL: 0 WARN: 0`. No timer of the generation was off: the switch had started `television-hook.timer` again, and under the reshaped unit (in that generation: `LoadCredential` twice, `DynamicUser=yes`) its runs end `television-apply: 192.168.1.10 carries what the tree carries (check)`; no `cannot read the key` line since 22:20, the last run finished at 01:08:04. That is the television session's work, read here only because this report had the watch as off.
- **The Borg job names its host**: `systemctl show -p Environment borgbackup-job-hetzner.service` carries `BORG_HOST_ID=evo-x2`. Not proven still: a run of the job. The first under it is the timer's, at 06:30 on 2026-12-23.

The rows "Generation", "Offsite Borg" and "Television hook watch" of section 1 are superseded by this addendum, and item f 1 is done. `doc-counts` is green on `c1e3e1514` (`nix build --no-link .#checks.x86_64-linux.doc-counts` rc 0 at 01:06). A deploy attempt of another session ran at 01:03 (`2026-12-23_01-03-49.log`) and was not read.

## 1. Live state at 21:45

| What                          | State                                                                                                                                                                                                                                                         |
| ----------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Generation                    | 1080, switched 2026-12-22 17:37:46 from `cb49cb736` (a commit of 06:28), activation exit 4; it carries neither the television hook reshape (in tree since `d4b9ef0fb`), nor §31, nor `BORG_HOST_ID`                                                           |
| Offsite Borg                  | The lock is cleared; the timer is active and fires next on 2026-12-23 at 06:30; until the next deploy the unit computes a random host id again, so another interrupted run would leave another lock to clear by hand                                          |
| Television hook watch         | `television-hook.timer` inactive, its last trigger 17:58:06; stopped by hand a second time after the evening's switch had started it at 17:38:05; its three runs under generation 1080 failed with the old error; owned by the session of the report of 18:15 |
| Hydra                         | `flakes:systemnix-evaluates` red on a `github:` tarball of a private repository (last read 2026-12-21)                                                                                                                                                        |
| Pressure                      | io PSI some avg10 2.5 % at 21:05 (the storm of the evening is over), MemAvailable 72 GB                                                                                                                                                                       |
| Deploy attempts of 2026-12-22 | 06-43 code 1 after 1388 s (`nh os switch` failed on a store path read with other contents), 11-46 code 12 after 1 s (guard trip 279 s before), 17-24 code 3 after 2597 s (switched), 17-49 code 1 after 51 s, 18-10 code 12 after 3 s                         |

## a) FULLY DONE

- **Runbook sections for the three repairs of 2026-12-20** (row 824, closed in the queue and its library): `docs/services/bank-sync.md` "The import timer and its stamp (2026-12-20)"; `docs/services/hydra.md` (`hydra_jobset_error`, two Traps bullets, the SQL line of "Verify by hand", read live); `docs/agents/storage.md` (the root trim of the build cache).
- **The Hydra cause corrected** in the runbook and both tick notes: `18f52c81` is not a vanished revision but a revision of a private repository, fetched as a tarball without a token (404).
- **§31 of the post-deploy battery** (`scripts/lib/wanted-timers-probe.sh`, `--section-31-only`): in tree; names every timer the running generation wants that is not running, a WARN and never a FAIL, and starts nothing. Proven by its fixture test (built as a flake check) and by one run on evo-x2.
- **The offsite Borg failure triaged and repaired** (queue row "Triage the offsite Borg run that exited 2 at 06:30:05 on 2026-12-16", closed in both surfaces by this commit): cause found in borg's source and measured, the stale lock cleared and proven free with borg's own class, `BORG_HOST_ID` in tree with its pin (the render check fails without it), the runbook written.
- **The README's Gatus stamp names its check**, and the prose count beside it says 366.
- **The legs the daemon's sweep skipped, run by hand** (Scope line), and the eval-only walk of the whole flake green in a clean worktree.
- **My duplicate of the hook-watch fix dropped** (it never left a worktree), and every worktree of this session removed.

## b) PARTIALLY DONE

- **The offsite Borg job.** The lock is free and the tree names the host; not proven is a run of the job itself (the first is at 06:30 on 2026-12-23), and what interrupted the run of 2026-12-12 06:31 is not known (no deploy log of that hour, no boot evidence, that part of the journal is gone). No archive of the nights from 2026-12-13 exists, because the seed never finished.
- **§31.** In tree and proven twice; not live until the next deploy, and it has met one host.
- **The three vHost findings of the first report** are unchanged as read at 18:27 and were not worked on in this stretch.

## c) NOT STARTED, and what was found on the way

- The television hook watch: its reshape is in tree; its deploy and its first passing run are the owning session's (report of 18:15).
- The Hydra token: an owner step.
- **The tree check `nix-import-lint` is red on master (three `NIL005 dangling-reference`, 484 files), not this session's:** `platforms/nixos/broadwell/forgejo-runner.nix` still names `platforms/nixos/secrets/forgejo-runner-broadwell.yaml`, a file that was committed on 2026-12-16 17:16 and removed the same evening (`3c402f742`; the module defaults its token to null when the file is absent); and `platforms/nixos/rpi3/default.nix` lines 363 and 368 name `netbird-rpi3.yaml`, which was never in the tree (the Pi's NetBird is off until that file exists). The eval-only walk does not build this check, so it blocks nobody's commit; the staged leg of the hook refuses a commit that stages those two files.
- The other open items of the two earlier reports.

## d) TOTALLY FUCKED UP

- **I wrote that the other session's hook-watch fix was deployed.** `systemctl show -p LoadCredential` printed `[unprintable]` and I read that as set; the unit file showed the old unit at 11:59. Nothing was built on the wrong reading; generation 1080 confirmed it.
- **A probe I believed read-only rewrote a file.** I called borg's `Lock(...)` without `acquire()` and then `release()`: the roster was saved again with the same content and the probe raised `NotMyLock`. The second probe used `acquire()` and read right.
- **I built a parallel fix for forty minutes** before looking for the session that owned the module.
- **The commit was refused and then swept.** The pre-flight of the worktree built three checks but not `doc-counts`; the hook then refused on `doc-counts` (a stale stamp my planned fix did not touch) and on a `nix-import-lint` binary missing from the unit's PATH; my script released the lease on the refusal, and seven minutes later the daemon committed the change without the hook. The legs were run by hand afterwards (Scope line). The pre-flight list of the guide names `doc-counts`; I had left it out.
- **This session lost about seven hours to seven cuts.**

## e) WHAT WE SHOULD IMPROVE, and the self-review

- **Before fixing a defect in another session's day-old module, look for that session**: worktrees under `~/.cache/<topic>/`, a report under `docs/status/` of the last hours, commits on the file.
- **A systemd property that prints `[unprintable]` says nothing.** Read the unit file.
- **A probe of a daemon's lock uses the daemon's own class and its real call path**, and says so in the runbook; `docs/services/offsite-borg.md` has the recipe.
- **"A switch restarts only a timer whose text changed" was an absolute I had not tested.** The evening's switch started the stopped timer at 17:38:05; the wording in the section, the guide and the changelog was corrected to what is known: nothing starts a stopped timer but a boot, a switch that changes its unit, or a person.
- **A doc-count stamp is the recorded result of a command, not a number in prose.** Re-derive with the embedded command, name the delta, re-stamp the result.
- **A guessed address is not a reading** (192.168.1.2 for the LAN probe; the address is 192.168.1.150).

## f) Next, ranked

1. A deploy of master: carries the hook-watch reshape, §31, `BORG_HOST_ID` and the changes of 2026-12-21 (owner: who deploys; the evening's attempts were refused by the guard gate three times).
2. After 06:30 on 2026-12-23: `journalctl -u borgbackup-job-hetzner.service --since 06:29`; the seed is the first complete archive (hours to days).
3. A read-only GitHub token for the Hydra evaluator, or the upstream spelling of `storage-collector`'s input as `git+` (owner).
4. The two dangling secret references of section c, for the sessions that own the broadwell runner and the Pi's NetBird.
5. The remaining items of the reports of 2026-12-21 04:01 and 06:34.

## g) Questions I cannot answer myself

- **Who deploys master next, and when?** Four sessions' fixes wait for it.
- **May the two lock files under `/mnt/hot/borg/stale-locks/2026-12-22-run-of-12-12/` be deleted?** They are the only copy of a lock nobody needs; the directory is root's.
- **The Hydra evaluator:** a read-only GitHub token in its nix config, or a push to `storage-collector` that spells the input as `git+`?
- **From the earlier reports, still open:** the power cut of the enclosure and the pool's mount source; `chmod 644` on the six dnsblockd files.

## Correction (2026-12-23 07:00 CET), appended; nothing above is rewritten

The sentence in section e, "nothing starts a stopped timer but a boot, a switch that changes its unit, or a person", is not what the evidence says, and the warning of section 31 carried the same words. The switch of 17:37:46 started the hand-stopped `television-hook.timer` at 17:38:05 although both unit files of generation 1080 are byte-identical to those of 1079 (`cmp` on `/nix/var/nix/profiles/system-1079-link` and `system-1080-link`, `television-hook.service` and `television-hook.timer`; the wants entry is in both) and no sudo command of that window names a timer (`journalctl _COMM=sudo --since '2026-12-22 17:37:30' --until '2026-12-22 17:38:20'`). A switch starts a stopped wanted timer without a change to its unit, by a mechanism this session did not establish: `timers.target` has the same text and the same 185 wants entries in both generations, and the deploy log does not name it. The warning's text and the changelog say so since the commit that carries this correction.
