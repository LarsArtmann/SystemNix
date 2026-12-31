# Offsite Borg fix: committed and proven, deploy pending (status, 2026-12-03 18:43)

**Scope:** continuation of the offsite-backup ("Why is offside backup broken?") session; root cause and diagnosis in
`2026-12-03_12-00_offsite-borg-root-cause-key-without-trailing-newline-diagnosed-fix-red-in-worktree-not-ported-status.md`.
Owner instruction this run: "just make it work". This report covers this run only.

**Headline:** the fix is in tree and proven at eval level (`7b70676a5`), no owner action is needed, and it is NOT live:
HEAD is undeployable for an unrelated reason (stale vendorHashes from today's lock waves), so the toplevel of the fix
commit is being built in a frozen worktree. Running system is still generation 1039.

## a) Fully done

| #  | Item                                                                                                                                                                                                                                                           | Evidence                                                         |
| -- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------- |
| 1  | Fixed the red worktree eval: template placeholder now `config.sops.placeholder.borg_ssh_key_raw`                                                                                                                                                               | `sops.nix:1184`                                                  |
| 2  | Render check reads `BORG_RSH` from the unit's `environment` attrset (the job's `environment` lands there, not in `serviceConfig.Environment`; first form died `attribute 'Environment' missing`)                                                               | `selftests.nix:1935`                                             |
| 3  | Toplevel eval green with the fix (worktree)                                                                                                                                                                                                                    | `/nix/store/6252pj8m...-nixos-system-evo-x2-...drv rc=0`         |
| 4  | Positive-render check eval green                                                                                                                                                                                                                               | `/nix/store/vc4dp66mw...-offsite-borg-positive-render-check.drv` |
| 5  | Mutation negatives, each restored atomically and verified by `cmp`: dropped `\n` → check rc=1 AND toplevel rc=1; template path moved → rc=1/rc=1; `BORG_RSH` pointed at the raw secret path → check rc=1 (toplevel stays 0 by design, the check owns that leg) | `~/.cache/offsite-borg-nl/mut.sh`, `top.*.log`                   |
| 6  | Ported to master, `nix-instantiate --parse` on all three files in the same call                                                                                                                                                                                | `git apply` clean                                                |
| 7  | Found and fixed a second eval site that enables `offsite-borg` without the sops module: the borg-restore-drill fixture needed a `borg-ssh-key` template stub (the pre-commit hook caught it, `attribute 'borg-ssh-key' missing`)                               | `fixtures-storage.nix:99-100`                                    |
| 8  | Full `nix flake check --no-build --all-systems --keep-going`: ONE failing check, `nix-email-contract` (`attribute 'authUsername' missing`, `tests/test-nix-email.nix:177`), reproduced on the PRE-fix worktree, so it predates this work                       | `~/.cache/offsite-borg-nl/fc2.log`                               |
| 9  | Fix is in HEAD: the auto-commit daemon swept the four files as `7b70676a5` (verified `git show --stat`: exactly my four files, nothing foreign)                                                                                                                | `git show --stat 7b70676a5`                                      |
| 10 | Residue cleaned: throwaway keys and known-hosts files in `~/.cache/borg-diag/` trashed (0 left), the first worktree removed, mutation backup trashed                                                                                                           | `ls`, `git worktree list`                                        |

## b) Partially done

| # | Item                                                       | State                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| - | ---------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1 | **Deploy**                                                 | Not fired. The 15:37 deploy of another session ran 6145 s, was refused in §11 (12 stale go-modules FODs + 4 `NOT REALISED` after today's lock waves) and printed `deploy exited code=0` WITHOUT switching: `/run/current-system` and `system-1039-link` unchanged. My commit's toplevel is building in `~/.cache/systemnix-forensics/offsite-borg-nl/wt2` (detached at `7b70676a5`, `--keep-going --no-link`, started ~17:2x, still building at 18:43: it is realising many new cargo inputs, 1502 paths copied so far, io PSI avg10 50). Log: `~/.cache/offsite-borg-nl/build.log`. |
| 2 | **Deploy-from-worktree plan**                              | Decided, not executed: `nix run .#deploy` from `wt2` once the keep-going build is rc=0, which deploys exactly `7b70676a5` (everything up to 13:37 today, without the later lock waves). Whether deploy.sh accepts a non-main worktree (it logs to `/var/log/systemnix-deploys`, uses a flock) is NOT verified.                                                                                                                                                                                                                                                                       |
| 3 | **Correcting the false "owner must replace the key" rows** | Not edited yet: `docs/todo/storage.md:370` (`[blocked:user]`), `TODO_LIST.md:174`, NOW pointer `TODO_LIST.md:27` ("owner holds the key material" is false), watch row `storage.md:372`. Deliberately deferred so they are written once with the deploy result. They are wrong on disk RIGHT NOW.                                                                                                                                                                                                                                                                                     |

## c) Not started

1. Post-deploy verification: rendered key is 484 bytes (root), `borg-offsite-key-check` passes, one manual `systemctl start borgbackup-job-hetzner.service` (or the 06:30 fire) creates the first archive, `backup_ever_succeeded{backup="offsite-borg"} 1`.
2. Runbook `docs/services/offsite-borg.md`: status header ("awaiting first deploy" is stale), Secrets row (secret is now `borg_ssh_key_raw` rendered by template `borg-ssh-key` to `/run/secrets/borg_ssh_key`), rotation recipe (must say: the stored value's final newline is supplied by the template).
3. `docs/services/offsite-borg-restore.md:237` secret-NAMES row (`borg_ssh_key` → `borg_ssh_key_raw`).
4. Lesson for `docs/agents/secrets.md` and AGENTS.md: `sops --set` from a `sed -z`-stripped value drops the final newline; sops-nix renders byte-exact; OpenSSH 10.6 refuses a key file without one; "invalid format" does not mean the key is corrupt. Fix at the source too: `~/.cache/borg-golive/rotate-key.sh` is a cache script (not in repo), so the lesson is the durable part.
5. Annotate the 2026-11-25 report §d1 (wrong diagnosis: the zeroed-seed control could not discriminate) and `docs/todo/monitoring.md:422`.
6. Negative-test legs for the new assertion in `scripts/negative-test-lints.sh` (the three mutations were run by hand this session, they are not persisted as a selftest).
7. Harvest of the 12:00 report's §f items (3, 7, 8, 9, 10, 11, 12): none harvested.
8. Remove `wt2` after the deploy.

## d) Went wrong

1. **First commit attempt was refused by the pre-commit hook** on the `fixtures-storage.nix` gap (caught late: I ported after evaluating only the toplevel and the one check, not the whole flake). Cost one hook run; the fix was two lines. Should have run `nix flake check --no-build --keep-going` in the worktree BEFORE porting.
2. **The daemon committed my four files before my own commit landed**, so the fix carries the message `chore: auto-commit 4 changed file(s) (heuristic)` and was committed `--no-verify` (the hook never passed on it as a commit; the tree-level flake check above is the evidence instead). It is no longer HEAD (five foreign commits on top), so amending would rewrite someone else's commit; left as is.
3. **Mutation 1 was a silent no-op on the first run** (`sed` escaping), and the script still printed `check rc=0 toplevel rc=0` for it. The `cmp` guard caught it (`MUT nonl: NO-OP`), and the rerun with a Python mutation failed both evals as required. Lesson: the guard paid for itself; a mutation harness without a no-op check would have produced a false "negative passes".
4. **`jobUnit.environment.BORG_RSH or toString svc.Environment`** parsed as a function call on the string (`or` binds to the key lookup); cost one extra eval. Parenthesised.
5. **A `sleep 240` progress poll** auto-backgrounded and I waited on it instead of doing the residue cleanup in parallel; minor.
6. **Estimated "then deploying from it" without checking deploy.sh's worktree behaviour**; unknown until tried (b2).
7. **Deploy 1's `deploy exited code=0` on a REFUSED deploy** is a trap I only caught because I also read `/run/current-system` and the profile number. (The pre-existing deploy.sh exit-code class, not introduced here, but worth a row: a refused battery should not print `code=0`.)

## e) Improve

- **Persist the three mutations as negative legs** (c6) so the contract survives the next refactor of `sops.nix` or `backup.nix`.
- **`sops-key-audit` could check trailing newline for secrets consumed as SSH identities**: only this one is (audited 12:00 report), so an allowlist-style rule "secrets used with `ssh -i` must be template-rendered with `\n`" is cheap; the assertion in `backup.nix` already pins this single case.
- **Rotate-key recipe as a repo script** instead of a cache-dir script that was then shredded: the newline bug lived in an untracked script nobody could re-read.
- **deploy.sh should exit non-zero when §11 refuses**, and the log line should say `REFUSED`, not `code=0`.
- **The 12:00 report's §f harvest is still open** (c7): rows stay wrong until it happens.

## f) Next (ranked)

1. Finish the `wt2` build; read `build rc=` and any `hash mismatch` from `~/.cache/offsite-borg-nl/build.log`.
2. If rc=0: deploy from `wt2` (`nix run .#deploy` there); if deploy.sh refuses a worktree, fall back to repairing HEAD's stale FODs with `scripts/fod-hash-diff.sh <deploy-log> --apply` and deploying from the main tree.
3. After the switch: `readlink /run/current-system` equals the newest `system-N-link`; boot entry anchored.
4. Verify the rendered key: 484 bytes, `ssh-keygen -y` loads it (root).
5. Start the job once by hand; first archive must exist; `backup_ever_succeeded 1`.
6. Rewrite `docs/todo/storage.md:370` + `TODO_LIST.md:174` (same title), NOW pointer `:27`; tick if the first archive exists; tick watch row `storage.md:372`.
7. Runbook + restore-doc updates (c2, c3).
8. Lesson in `docs/agents/secrets.md` + AGENTS.md (c4).
9. Annotate the 2026-11-25 report §d1 and `docs/todo/monitoring.md:422` (c5).
10. Negative legs in `scripts/negative-test-lints.sh` (c6).
11. Harvest the 12:00 report §f (c7).
12. Remove `wt2`.
13. Repair HEAD's stale vendorHashes (foreign lock wave; `fod-hash-diff.sh --apply`) so the shared tree is deployable again.
14. `nix-email-contract` red on HEAD (`authUsername` missing): find the owner session or queue it.
15. Deploy.sh exit code on a refused battery (e4).
16. Check whether the StorageBox still authorizes the r2 public key (fingerprint `SHA256:PDrUYQYYQ+c9eR4EUwBVyaE/Oy8IhRgCCzgH3nmLfp0`) since nothing authenticated after 2026-11-04; step 5 answers it.
17. `docs/services/offsite-borg.md` go-live checklist: mark the "key-only auth proven" step with the newline caveat.
18. sops-nix template consumers audit: any OTHER secret that is a file consumed byte-exact by a tool expecting a trailing newline (known_hosts proven insensitive).
19. Trash `~/.cache/borg-diag/{e1..e6,*.log,*.out,*.err}` residue (left: logs only).
20. Clean `~/.cache/offsite-borg-nl/` after the deploy.
21. Status report self-harvest: put items 13-15 into TODO_LIST + domain libraries.
22. Gatus/backup-coordination: confirm the "All Backups Healthy" check flips after the first offsite archive.
23. First real `borg-restore-drill` run against the StorageBox once an archive exists (reads `/run/secrets/borg_ssh_key`, path unchanged).
24. borg cache/config dirs on `/mnt/hot/borg` should become non-empty after the first run; confirm.
25. Confirm the job's `restartUnits` template entry does what is expected on the next key rotation (job restarts, not the box).
26. Confirm `scripts/lib/offsite-borg-smoke.sh` pre-deploy §13 still passes with the new key-check text.
27. Confirm post-deploy §16 smoke passes after the real deploy.
28. Journal of the first successful fire: archive name + duration + bytes; record in CHANGELOG.
29. CHANGELOG entry for the fix.
30. `docs/agents/storage.md:119` offsite-borg pointer: update from "DEPLOYED DORMANT" to live state.
31. DOMAIN_LANGUAGE: no change needed (checked mentally; `borg_ssh_key` is not a glossary term).
32. `docs/status/2026-12-03_12-00_...` report: add "EXECUTED" pointer to this report.
33. Check the oneshot+`Persistent` timer behaviour: with the manual run at step 5, does the 06:30 fire still run the same night (expected yes; verify).
34. Watch the first-night prune/compact leg of the job (first run with an empty repo: `init-on-first-init`).
35. IO PSI was 40-50 during the build; confirm the memory guard did not trip during the deploy (deploy refused for 60 min after a trip).
36. If the `wt2` deploy succeeds, re-deploy from main once 13 is done so the shared tree and the running generation stop diverging.
37. Confirm the fix commit's hook-evaded lint: run shellcheck on the rendered key-check script is not applicable (Nix string), but run `nix fmt -- --fail-on-change` on the four files in main (done in worktree only).
38. `docs/todo/pipeline.md`: row for "hook-refused commit, then daemon sweeps the files `--no-verify`" (the lint legs are skipped for that content).
39. Re-verify `sops-key-audit` on the deployed generation names `borg_ssh_key_raw` (eval-level OK per 12:00 report; runtime manifest check §19 at deploy).
40. Backlog-flow probe after the row edits (queue one-liner and library row must not drift).
41. Remove the stale `[blocked:user]` tag from any dashboard/queue digest that cached it (nextd refresh; verify with the next-queue skill).
42. StorageBox quota after the first archive (BX11, 1 TB; seed ~646 G raw before dedup/compression).
43. Confirm the exclude list still matches the owner-set paths on the first run (`backup.nix` untouched there).
44. Ask the owner about a second offsite target only after this one has 7 green nights.
45. Confirm `backup_age_hours` decays from 999 after the first archive.
46. Confirm the Discord OnFailure path is silent after the fix (no `notify-failure@` for the hetzner job).
47. Confirm pre-deploy §11 on MY deploy log: it realises the fix commit's FOD set and reports PASS lines, not WARN-degrade.
48. Capture the deploy log path in the CHANGELOG entry.
49. Nothing else was researched outside this session's scope, per instruction.

## g) Questions I cannot answer myself

1. **Deploy source:** if the `7b70676a5` build is clean, do you want me to deploy from the frozen worktree (skips today's later lock waves until the next main-tree deploy), or wait until HEAD's stale vendorHashes are repaired and deploy from main? Default I will take on "go": worktree.
2. **Who owns today's lock wave repair** (12 stale go-modules FODs, the 15:37 deploy refused)? If nobody, I run `scripts/fod-hash-diff.sh /var/log/systemnix-deploys/2026-12-03_15-37-54.log --apply` as item 13.
3. **Manual first run:** after the deploy, may I start `borgbackup-job-hetzner.service` once by hand (about 646 G raw seed to the StorageBox, hours of upload) instead of waiting for the 06:30 timer?

## Self-harvest

NOT HARVESTED at authoring (rows in `docs/todo/storage.md` and `TODO_LIST.md` are still the false 2026-11-25 wording; item f6 is the first edit after the deploy). Deliberately deferred, not skipped: writing the rows before the deploy result would need a second rewrite.
