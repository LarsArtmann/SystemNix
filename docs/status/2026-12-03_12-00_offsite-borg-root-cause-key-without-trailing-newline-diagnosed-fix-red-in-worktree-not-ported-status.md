# Offsite Borg: root cause found (the stored SSH key lacks its final newline, not a dead seed), render fix RED in a worktree, nothing ported or deployed

**Session:** 2026-12-03, about 10:40 to 12:00 CET. Trigger: the owner asked "Why is offside backup broken?" (the offsite Borg leg, `borgbackup-job-hetzner`).
**HEAD at report time:** `b9df0a22c` (main tree clean; nothing of this session is in it except this report).

## Scope line

**Verified in this session (command and result):**

- Live state, read as user `lars`: `journalctl -u borgbackup-job-hetzner.service --since 2026-11-26` captured to `~/.cache/borg-journal.txt` (74 lines): 7 fires (2026-11-27 to 2026-12-03, each 06:30:00), 7 × `offsite-borg: the sops secret borg_ssh_key is not a loadable private key`, 7 × `Control process exited, code=exited, status=1/FAILURE`, 7 × `Triggering OnFailure= dependencies`, 0 lines from the borg run itself.
- `busctl get-property` on the unit: `ActiveState "failed"`, `Result "exit-code"`, `Type "oneshot"`, `ExecMainStatus 0` (the failure sits in `ExecStartPre`, before borg). Timer next elapse decodes to 2026-12-04 06:30 CET.
- `ls -la /var/lib/borg-offsite/`: empty, no `.last_success` (directory mtime 2026-11-25 21:04). `ls -la /mnt/hot/borg/{cache,config}`: both empty, untouched since 2026-11-04 07:29.
- `/var/lib/prometheus-node-exporter/textfile_collectors/backups.prom`: `backup_healthy{backup="offsite-borg"} 0`, `backup_age_hours 999`, `backup_ever_succeeded 0`.
- `git log -- platforms/nixos/secrets/borg.yaml`: two commits (`1c7e85bc3` 2026-09-22, `930984561` 2026-11-03 21:46); sops metadata `lastmodified: "2026-11-03T20:40:35Z"`; `git status` clean for that file (worktree equals HEAD).
- Plaintext LENGTHS of the four secrets derived from the ciphertext alone (AES-GCM length equals plaintext length; no decryption, no key material read or printed), with known-value controls: `borg_password` 64 (documented 64, OK), `borg_repo` 49 (the known repo string, OK), `borg_known_hosts` 1254 (the harness file on disk is 1255), `borg_ssh_key` **483**.
- Throwaway experiment, no real key involved: `ssh-keygen -t ed25519` with the r2 comment (70 bytes) writes a 484-byte file. The job's own binary from the live unit, `/nix/store/r8ifq0dl070z8namhk6mirxschy9lc8a-openssh-10.6p2/bin/ssh-keygen -y -P "" -f`, answers: 484 bytes (newline-terminated) rc=0; **483 bytes (trailing newline removed) rc=255 `Load key "...": invalid format`**; 485 bytes (two newlines) rc=0. `ssh -vv -i <483-byte file>` prints `identity file ... type -1`.
- `ssh-keygen -F` against a `known_hosts` file without its final newline still matches the last line (rc=0): `borg_known_hosts` (same 1254-byte storage pattern) is not affected.
- Harness scripts still on disk in `~/.cache/borg-golive/`, read: `rotate-key.sh` (mtime 2026-11-03 21:40, the minute the sops file was last modified) strips the final newline before `sops --set` and then shreds the key file. `auth-test.sh`, `auth-verbose.sh`, `key-fingerprint.sh` (2026-11-04 04:11 to 04:28) extract the value with `awk '... {sub(/^    /,""); print}'`, which adds one.
- `~/.cache/borg-golive/borg_fp_key.pub` (152 bytes, 2026-11-04 04:12): fingerprint `SHA256:PDrUYQYYQ+c9eR4EUwBVyaE/Oy8IhRgCCzgH3nmLfp0`, key blob and comment identical to the documented r2 public key in `docs/services/offsite-borg.md`.
- Source of the live `sops-install-secrets` binary (`/nix/store/pqgddrsav2ggfz6bsjknbmw50b7d93cm-source/pkgs/sops-install-secrets/main.go`): secrets are written byte-exact (`s.value = []byte(strVal)`, `os.WriteFile`); templates are a string replace written verbatim; changed secrets only `try-restart` units that already run; placeholders are named by secret NAME (`mapAttrs (name: ...) config.sops.secrets`).
- Worktree `/home/lars/.cache/systemnix-forensics/offsite-borg-nl/wt` (detached at `b7bc72a9d`): `nix-instantiate --parse` rc=0 on all three edited files. `nix fmt -- --fail-on-change` on the three files: rc=1 "unexpected changes", the formatter rewrote `sops.nix` and `backup.nix`; a clean second run was not made. `nix eval --raw .#checks.x86_64-linux.offsite-borg-positive-render.drvPath` rc=1 (22 s). `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` rc=1 (2 min 33 s). Both: `error: attribute 'borg_ssh_key' missing at .../modules/nixos/services/sops.nix:1186:28`.
- Pressure before the evals: io PSI some avg10 2.38, MemAvailable 67 GiB, SwapFree 41 GiB.

**NOT verified here:**

- That the stored 483 bytes are a complete key once a newline is added. I cannot read `/run/secrets/borg_ssh_key` (root 0400) and did not probe `sudo` or decrypt. It is inferred from three independent readings: the 11-25 structural decode (complete container, valid padding, public half intact), the length 483 = 484 - 1, and the 2026-11-04 harness (`ssh-keygen -y` and key-only `ssh` rc=0 on a copy of the same sops value, which never changed since).
- That the StorageBox still authorizes the r2 public half. No network probe was made (it needs the key).
- The fix. It is red in the worktree, not ported, not committed, not deployed. No mutation negative was run.
- The fires before 2026-11-27 (9 nights 203/EXEC, 2026-11-16, 9 fires 2026-11-17 to 25, 2026-11-26) are taken from `docs/status/2026-11-25_17-30_...` and `docs/todo/storage.md` row 372, not read live: the retained journal starts 2026-11-27 06:30.
- Whether HEAD is deployable today (the 07:25 report calls it not deployable). Not re-checked.
- Nothing was read in `docs/agents/secrets.md` and the sops skill was not loaded (no `sops` command was run).
- CI was not read (the harness banner says the secret history scan is red; that is the rowed T01 item).

## a) FULLY DONE

| # | What                                                                                                                              | Evidence                                                                                           |
| - | --------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------- |
| 1 | Root cause of the offsite Borg outage, with a reproduction on the job's own `ssh-keygen`                                          | section d1: a valid key without its final newline gives the exact live error                       |
| 2 | The 2026-11-25 diagnosis ("the stored seed does not belong to the stored public half") shown to be a non-discriminating inference | its control (zeroed seed) and the real cause (no newline) print the same generic `invalid format`  |
| 3 | The 2026-11-04 "auth rc=0" explained: the probe harness added the newline the stored value lacks                                  | `awk ... print` in the three harness scripts; `writeSecrets` in sops-install-secrets is byte-exact |
| 4 | Live state read and the marker-fix watch expectation confirmed (row 372)                                                          | 7 fires failed before borg, empty marker dir, metrics 0 / 999 / 0                                  |
| 5 | Option (a) of the queued row ("re-store the original r2 private key file") shown to be void                                       | `rotate-key.sh` shreds `borg_ed25519` right after `sops --set`                                     |

Nothing is committed. No row, doc or report other than this file was written.

## b) PARTIALLY DONE

| # | What works now                                                                                                                                                                                                                                                                                                                                                                                     | What remains                                                                                                                                                                                                                                                               | Blocker                 | Effort           |
| - | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------- | ---------------- |
| 1 | Render-side fix drafted in the worktree: a sops-nix template `borg-ssh-key` owns `/run/secrets/borg_ssh_key` with `content = "<placeholder>\n"`, the raw value moves to `/run/secrets/borg_ssh_key_raw`, job `BORG_RSH` and the key pre-flight read the template path, a `config.assertions` entry pins "ends with a newline" and the path, the `offsite-borg-positive-render` check pins the same | One wrong name: the placeholder is `config.sops.placeholder.borg_ssh_key_raw` (named by secret name), the draft says `borg_ssh_key`. Then: both evals green, two mutation negatives (no `\n`, moved path), `--fail-on-change` clean, port to master with a pathspec commit | Stopped for this report | S (about 30 min) |
| 2 | Diagnosis written here                                                                                                                                                                                                                                                                                                                                                                             | Row and doc corrections (see f)                                                                                                                                                                                                                                            | Stopped for this report | S                |

## c) NOT STARTED

- Port to master, commit, deploy. The main tree is untouched.
- Row rewrite in `docs/todo/storage.md` (row 370, `[blocked:user]`) and its queue twin (`TODO_LIST.md` row 174), and the NOW-block pointer (`TODO_LIST.md` line 27 says "owner holds the key material", which is false).
- Tick of the watch row `docs/todo/storage.md` 372 (its expectation holds live today).
- In-place annotation of the 2026-11-25 report (section d1).
- Runbook `docs/services/offsite-borg.md`: the status header still says "enabled, awaiting first deploy"; the Secrets row and the rotation recipe need the newline rule.
- Lesson in `docs/agents/secrets.md` / `AGENTS.md`.
- Post-deploy live legs (rendered key 484 bytes, pre-flight passes, first archive, `--stats` against the 800 G trigger).
- Clean-up: throwaway keys under `~/.cache/borg-diag/`, the worktree.

## d) TOTALLY FUCKED UP

### d1. The offsite backup has never produced an archive because the stored SSH key lacks its final newline (Critical, data durability)

- **What is broken.** `borgbackup-job-hetzner` has failed every fire since the service went live: 27 by record (9 nights 203/EXEC on the tripwire path, 1 on 11-16, 9 on 11-17 to 25 on `Load key ... invalid format` then `Permission denied (publickey,password)`, 1 on 11-26, 7 on 11-27 to 12-03 at the key pre-flight; the last 7 read live today). `/mnt/hot/borg/{cache,config}` have been empty since 2026-11-04. There is no offsite copy.
- **Root cause.** `rotate-key.sh` stored the r2 key with `PRIV=$(sed -z 's/\n/\\n/g' key | sed 's/\\n$//')` and `sops --set`, which drops the file's final newline. sops-nix renders the value byte-exact, so `/run/secrets/borg_ssh_key` is 483 bytes. OpenSSH 10.6p2 refuses a private key file whose last line is not newline-terminated with the bare `invalid format`. Reproduced with the job's own binary on a throwaway key: 483 bytes rc=255, 484 bytes rc=0.
- **Why it looked fixed on 2026-11-04.** The auth harness extracted the value with `awk ... print`, which re-adds the newline. It proved a 484-byte copy, not the 483-byte file the job reads. The r2 public half IS installed on the StorageBox (that probe went rc=0).
- **Why the wrong diagnosis held for 8 days.** The 11-25 control (zeroed seed) prints the same generic error, so "seed does not match" was one of two explanations and the other was never tested. The row went `[blocked:user]` with "replace the key".
- **Impact of the wrong diagnosis.** The owner was asked for key material that is not needed. Option (a) was impossible anyway: the script shredded the only file copy. Option (b) (new pair) would have worked but costs a StorageBox ceremony for nothing.
- **Mitigation.** None live. The render-side fix in the worktree needs one name corrected and a deploy.

### d2. My own work is red, and I stopped there (Medium, mine)

- The worktree fix fails both evals: `attribute 'borg_ssh_key' missing` at `sops.nix:1186`. sops-nix names placeholders by secret name (`borg_ssh_key_raw` after my rename), not by key. I read `placeholderBySecretName` in `manifest-for.nix` and still wrote the key name.
- The worktree discipline held: the shared tree never saw the broken edit, every other session's eval was unaffected.
- Not done: mutation negatives, a clean `--fail-on-change` run, the port.

### d3. Mistakes of this session (Low, no damage)

1. My first journal read printed nothing because I wrote a function definition into a pipeline. An empty read is not evidence; the second read went to a file.
2. I printed the first 80 lines of the `sops-install-secrets` ELF binary into the session (it is a binary, not a script). Waste only.
3. The first ciphertext-length one-liner crashed (my pattern dropped the `=` padding). The second run carried three known-value controls and all three matched.
4. One `rm -f` was blocked by the guard (I switched to `trash`); one `rg` call put its flags after `--`.
5. Throwaway key files are still in `~/.cache/borg-diag/` (`k`, `k_nonl`, `k_2nl`: a never-used ed25519 pair, plus its public halves and the captured logs).

## e) WHAT WE SHOULD IMPROVE

| # | Pattern                                                                                    | Impact                                                  | Fix                                                                                                                                                                                                                                                    |
| - | ------------------------------------------------------------------------------------------ | ------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1 | A verification harness that re-serializes its input proves the harness, not the consumer   | 27 dead nights behind an "auth rc=0"                    | Verify with the consumer's own reader on the consumer's own path. For a sops secret that means the rendered `/run/secrets/<name>` file, read as root, never a copy rebuilt from `sops -d`                                                              |
| 2 | A control experiment that reproduces an ERROR is not a diagnosis                           | 8 days on the wrong cause, an owner blocked             | A control must reproduce the cause: name every input that can produce the message and test them one by one (here: length 483 against the 484 a key of this comment must have)                                                                          |
| 3 | Secrets stored through `sops --set "$(...)"` lose the trailing newline of file-like values | Any OpenSSH key stored that way is unloadable           | File-like secrets are rendered newline-terminated by a template (this fix), and the rotation recipe in the runbook stores the file, never a command-line value (which also breaks the "never a key on a command line" rule; `rotate-key.sh` does both) |
| 4 | "Load key: invalid format" names neither the secret nor the reason                         | nine nights without a pointer                           | The key pre-flight exists since gen-1031; the worktree version also prints the parser's reason                                                                                                                                                         |
| 5 | The pre-deploy battery has no leg for "rendered key file is loadable"                      | the class reaches the nightly job instead of the deploy | A root-read leg in post-deploy section 16: `ssh-keygen -y -f /run/secrets/borg_ssh_key` as root, or at least "last byte is a newline"                                                                                                                  |
| 6 | `~/.cache/borg-golive/rotate-key.sh` is still there with both defects                      | the next rotation repeats them                          | Fix or trash it (owner directory, outside the repo)                                                                                                                                                                                                    |
| 7 | The queue carried a diagnosis no one re-verified for 8 days                                | an owner ask with a wrong premise                       | The "spot-verify the claimed premise at queueing time" rule should also apply to `[blocked:user]` rows before the owner is asked                                                                                                                       |

## f) Up to 50 things to do next (ranked by impact; 15 real items, not padded)

| #  | Task                                                                                                                                                                                                                                                                                                                               | Impact   | Effort | Category      | Who                         |
| -- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- | --------------------------- |
| 1  | In the worktree: change the placeholder to `config.sops.placeholder.borg_ssh_key_raw`; both evals green; two mutation negatives (template without `\n`, template path moved) must fail both evals, restore atomically; `nix fmt -- --fail-on-change` clean                                                                         | Critical | S      | Bug           | agent                       |
| 2  | Port to master as a pathspec commit (three files), then verify the evo-x2 toplevel eval on master at a quiescent moment                                                                                                                                                                                                            | Critical | S      | Bug           | agent                       |
| 3  | Rewrite `docs/todo/storage.md` row 370 and `TODO_LIST.md` row 174 with the same new title: `[blocked:deploy]`, cause = missing newline, fix in tree, verification legs listed in item 9; fix the NOW pointer at `TODO_LIST.md` line 27                                                                                             | Critical | S      | Documentation | agent                       |
| 4  | Deploy (once HEAD is deployable; the first run then comes from the 06:30 timer: sops-nix only try-restarts running units, so the deploy itself starts nothing)                                                                                                                                                                     | Critical | M      | Bug           | agent or owner (question 2) |
| 5  | Live legs after the deploy: `sudo stat -c %s /run/secrets/borg_ssh_key` reads 484; the next 06:30 fire passes the key pre-flight; journal shows `borg init` / create; `.last_success` appears; `backup_ever_succeeded{backup="offsite-borg"} 1`; first-run `--stats` against the 800 G BX21 trigger (rows `storage.md` 49 and 338) | Critical | S      | Bug           | agent                       |
| 6  | If the first fire answers `Permission denied (publickey,password)`: the r2 public half is gone from the StorageBox; fall back to the old row's option (b) (new pair, `install-ssh-key`, store WITH the newline)                                                                                                                    | Critical | S      | Bug           | owner                       |
| 7  | Tick `docs/todo/storage.md` row 372 (watch: the fire must fail without touching `.last_success`) with today's evidence                                                                                                                                                                                                             | High     | S      | Documentation | agent                       |
| 8  | Annotate `docs/status/2026-11-25_17-30_...status.md` section d1 in place (appendix, non-destructive): the seed inference is wrong, the cause is the missing newline                                                                                                                                                                | High     | S      | Documentation | agent                       |
| 9  | `docs/services/offsite-borg.md`: status header (deployed since November, zero archives), Secrets row (consumed through the `borg-ssh-key` template), rotation recipe with the newline rule                                                                                                                                         | High     | S      | Documentation | agent                       |
| 10 | Lesson in `docs/agents/secrets.md` and one line in `AGENTS.md`: verify on the consumer's path; the newline trap; length-from-ciphertext as a no-decrypt check                                                                                                                                                                      | High     | S      | Documentation | agent                       |
| 11 | Annotate `docs/todo/monitoring.md` row 422: 27 failed fires, `OnFailure` triggered on 7 of 7 live-read fires, no page reached the owner for 17 days                                                                                                                                                                                | High     | S      | Bug           | agent                       |
| 12 | Post-deploy section 16 leg: rendered key file is loadable (root read)                                                                                                                                                                                                                                                              | Medium   | S      | Feature       | agent                       |
| 13 | `~/.cache/borg-golive/rotate-key.sh`: fix the newline strip and the command-line key, or trash it                                                                                                                                                                                                                                  | Medium   | S      | Cleanup       | owner                       |
| 14 | Trash the throwaway keys in `~/.cache/borg-diag/` (`k`, `k_nonl`, `k_2nl`, public halves); `git worktree remove --force` the worktree after the port                                                                                                                                                                               | Low      | S      | Cleanup       | agent                       |
| 15 | No row needed, recorded only: the borg key is the only sops secret used as an SSH identity (`rg` over `modules/`, `platforms/`, `lib/`: no other `-i /run/secrets/` or `IdentityFile`), and `borg_known_hosts` is proven insensitive to its missing newline                                                                        | none     | none   | none          | none                        |

## g) Questions I cannot answer myself

1. **Did anything change on the StorageBox since 2026-11-04?** (password reset done, keys removed or re-pasted in the console?) I cannot probe: the only identity that can look is the stored key, which is root-only here and unloadable until the fix renders. If the r2 public half is still there the next 06:30 fire just works; if not, item 6 applies.
2. **Who deploys next?** May this session deploy HEAD once the worktree is green, or do you own the next deploy? The 07:25 report calls HEAD not deployable (stale vendor hashes); I did not re-check that.
3. **Which fix layer do you want?** (A) the render-side newline through a sops-nix template that owns `/run/secrets/borg_ssh_key` (in the worktree, no key handling, survives the next rotation stored the same way); (B) additionally re-store the value newline-terminated at the data level (needs the host age key through `sudo`, so it is yours or a sudo-capable session's). I recommend A only.

## h) Self-review

- **What did you forget?** The sops-nix placeholder naming (I read the line and wrote the wrong name). The clean `--fail-on-change` re-run. The throwaway key files are still on disk. I did not run `scripts/session-start-probe.sh` at session start.
- **What is stupid that we do anyway?** Storing key files through `sops --set` with a shell-mangled value, and verifying them with a harness that rebuilds the file.
- **What could you have done better?** I nearly accepted the documented seed diagnosis: what broke it was arithmetic (483 against 484), not suspicion. I should start every "the docs say X" with "what reading would distinguish X from its alternatives".
- **What can you still improve?** Finish items 1 and 2; write the rows so no dispatched session repeats the wrong owner ask.
- **Did you lie?** No. Two things are inference and are labelled so above: the stored bytes are a complete key, and the StorageBox still holds the public half.
- **Scope creep?** Yes, some. The question was "why". I went on to draft a fix without being asked. It is within this repo's fix-on-sight rule and it never touched the shared tree, but it is unrequested work and it is currently red.
- **Split brains?** None in the tree. The drafted fix deliberately leaves a second, unused copy of the key on disk (`/run/secrets/borg_ssh_key_raw`, root 0400, ramfs) next to the rendered one; if that is unwanted, the raw secret needs a different shape.
- **Tests?** None added beyond the drafted positive-render guards and the `config.assertions` entry. No negative leg yet. The existing eval caught my own bug, in the worktree.
- **Inherited claims re-verified?** Two. The 11-25 seed claim: re-checked against its own control, found non-discriminating, replaced. The 11-04 "auth rc=0": re-read in the harness scripts on disk, found true for a re-serialized copy.

## Harvest log

**NOT HARVESTED at authoring.** The owner asked for this report and a stop. Owed on the next instruction: section f items 3, 7, 8, 9, 10, 11 and 12 (row rewrites, the tick, the annotations, the docs, one feature row). Until then `TODO_LIST.md` line 27 and row 174, and `docs/todo/storage.md` row 370, still carry the wrong diagnosis and the wrong owner ask.
