# Status 2026-12-06 22:50: `task` was dead on every command for 8 h 37 min (the taskrc include names a path sops-nix never writes): root caused, fix proven on a scratch taskrc, interim symlink live, fix queued and NOT in tree (full status, self-review, next tasks)

**Session:** 2026-12-06, about 21:40 to 23:05 CET. Prompt 1: a pasted `task show` error plus "How should we deal with this?". Prompt 2: "I ran: sudo ln -s …" plus "What did you forget? What could you have done better? What could you still improve?" and the status report request.
**Scope:** only the Taskwarrior include failure and what I noticed on the way. Files touched by this session: this report, `TODO_LIST.md`, `docs/todo/services.md`, `docs/todo/pipeline.md`. No code, no deploy. HEAD at report time: `5a6852234` (`git rev-parse --short HEAD`, 2026-12-06 22:50:11 CET; the tree was clean at that moment and this tree gets a daemon commit every few minutes, so the pin ages fast).

## Scope line

**Verified here, first-hand** (command or artifact in brackets, all on 2026-12-06 CET):

1. The two paths. `ls -la /run/secrets/taskwarrior-sync-config` at about 21:45: `No such file or directory`. `stat -c '%n %U:%G %a %s bytes' /run/secrets/rendered/taskwarrior-sync-config`: `lars:users 400 87 bytes`, listed by `ls -la /run/secrets/rendered/` with mtime 19:19 (the gen-1041 activation). The raw secret `/run/secrets/taskchampion_sync_encryption_secret` is present too (`lars:users`, 64 bytes).
2. The include line. `grep -n "include\|encryption" /home/lars/.config/task/home-manager-taskrc`: exactly one hit, line 24, `include /run/secrets/taskwarrior-sync-config`. The user file `~/.config/task/taskrc` (52 bytes) includes that HM file. The store copy holds no `encryption` line.
3. Severity before the workaround. `task count`, `task next`, `task export`, `task show sync.server.url`, `task diagnostics`: each rc=2 with one output line (`Could not read include file …`).
4. The fix on a scratch taskrc. `~/.cache/taskwarrior-include-fix/taskrc` is the HM file with only the include path replaced (one line differs): `task rc:<scratch> count` rc=0, and `task rc:<scratch> rc.verbose=nothing show sync.encryption_secret` equals the rendered fragment (sha256 of the extracted field compared on both sides: MATCH; value length 64; the value was never printed and never written to disk).
5. The source. `platforms/common/programs/taskwarrior.nix:100-103` (`lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''include /run/secrets/taskwarrior-sync-config''`), `modules/nixos/services/sops.nix:337-342` (the secret) and `:835-845` (the template `taskwarrior-sync-config`), both behind `svcEnabled "taskchampion-config"` (`sops.nix:62`).
6. When it went live. `/nix/var/nix/profiles`: `system-1039-link` 2026-12-02 13:42, `system-1040-link` 2026-12-06 13:42, `system-1041-link` 2026-12-06 19:23. `readlink /run/current-system` is the system-1041 target. `~/.config/task` has mtime 2026-12-06 13:35.
7. Deploy and gate context. `pgrep -af 'bin/deploy|nh os|switch-to-configuration'` through `scripts/redact-argv.sh`: empty at about 21:45. Tail of `/var/log/systemnix-deploys/2026-12-06_18-36-33.log`: `⚠ Some smoke checks failed — review above`, then `deploy exited code=0 at 2026-12-06 19:31:15 after 3282s`. `/var/lib/memory-emergency-guard/last-trip` is `1796589152`; `date -d @1796589152` is 2026-12-06 21:32:32 CET.
8. The backup timer. `journalctl --user -u taskwarrior-backup.service --since "2026-12-06"`: one run, 00:02:33, success. `taskwarrior.nix:203-207`: `OnCalendar = "daily"`, `Persistent = true`, `RandomizedDelaySec = "30m"`.
9. Other callers. `rg` for `task (add|import|modify|done|export|count|list|next|sync|show)` over `scripts/ modules/ platforms/ lib/ pkgs/ .githooks/ .github/` (non-markdown): one hit, the backup (`taskwarrior.nix:180`).
10. The Pi. `nix eval` on `.#nixosConfigurations.rpi3-dns.config…`: `home-manager.users` is `lars,root`; `home-manager.users.lars.programs.taskwarrior.enable` is `false`; `…programs.taskwarrior.extraConfig` is empty; `sops.templates` is `dns-failover-env` only; `services.taskchampion-config.enable` does not exist (attribute error, rc=1).
11. After the owner's symlink (mtime 22:12): `ls -la /run/secrets/taskwarrior-sync-config` shows it pointing at the rendered file. At 22:20: `task count` rc=0, `task next` rc=0 (48 lines), `task export` rc=0 (178 lines), `task diagnostics` rc=0 (28 lines), and the live `task show sync.encryption_secret` equals the rendered fragment (same hash compare, MATCH).
12. Reports on this topic. `rg -l -i "taskwarrior|taskchampion" docs/status/` (outside `archived/`) names two reports since the rotation: `2026-12-03_14-06_taskwarrior-sync-secret-rotated-to-sops-…` and `2026-12-04_21-18_rpi3-dns-sops-consumer-guards-…`. Only the first mentions `/run/secrets/taskwarrior-sync-config`, as the intended path.

**NOT verified here:**

- `task sync` was not run (it writes to the sync server; nobody asked).
- The fix is not written, not evaluated and not deployed. The derived form (`osConfig.sops.templates.<name>.path`) is read from one existing use (`platforms/nixos/desktop/quickshell.nix:159`), not tried in `taskwarrior.nix`, and not tried on darwin.
- Whether sops-nix removes the foreign symlink at its next activation: not read, not tested.
- A failed backup was not observed. "Tonight's run would have failed" follows from rc=2 on `task export` before the symlink, by construction.
- The deploy refusal until about 22:33 is taken from the AGENTS.md rule (60 minutes after a guard trip) plus `last-trip`. `scripts/deploy.sh` was not read for it.
- Which smoke checks failed in the 18:36 deploy: not inspected.
- The CI notice in the session banner (Negative lint tests, run 47694825996): not inspected, out of scope.
- The 2026-12-04 21-18 rpi3 sops-consumer report and the 2026-12-06 22:10 summit-planner report: not read.
- `scripts/session-start-probe.sh` was not run at session start.
- macOS: nothing run, nothing checked.
- The rotation report's other 49 follow-ups: not triaged.

## 1. Verdict in one paragraph

Every `task` command on evo-x2 exited 2 from the gen-1040 switch (13:35) until the owner created a symlink at 22:12. The taskrc written on 2026-12-03 includes `/run/secrets/taskwarrior-sync-config`, and sops-nix never writes that path: templates render under `/run/secrets/rendered/`, only plain secrets sit directly in `/run/secrets/`. The fragment itself is correct and in place. Nothing is lost and no secret leaked. `task` works now only through a hand-made root symlink that no config owns and that disappears at the next reboot. The fix (derive the include path from the sops template) is proven on a scratch taskrc and queued as three queue rows plus one library row. It is NOT in the tree: I wrote no code, per "wait for instructions".

## 2. What was asked

1. `task show` printed `Could not read include file '/run/secrets/taskwarrior-sync-config'.` and the owner asked "How should we deal with this?"
2. The owner ran the interim symlink I proposed and asked what I forgot, what I could have done better, what I could still improve, and for this report.

## 3. What was done, with evidence

| #  | Step                                              | State    | Evidence                                                                               |
| -- | ------------------------------------------------- | -------- | -------------------------------------------------------------------------------------- |
| 1  | Locate both paths                                 | done     | scope line 1, 2                                                                        |
| 2  | Measure the severity                              | done     | scope line 3                                                                           |
| 3  | Prove the fix on a scratch taskrc                 | done     | scope line 4                                                                           |
| 4  | Find the source lines                             | done     | scope line 5                                                                           |
| 5  | Date the breakage                                 | done     | scope line 6                                                                           |
| 6  | Read the deploy and gate context                  | done     | scope line 7                                                                           |
| 7  | Blast radius: backup timer, other callers, the Pi | done     | scope line 8, 9, 10                                                                    |
| 8  | Answer 1: root cause, impact, fix, interim        | done     | chat; its gaps are in §5d                                                              |
| 9  | Verify the owner's interim                        | done     | scope line 11                                                                          |
| 10 | Tree fix                                          | not done | waiting for instructions                                                               |
| 11 | Post-deploy leg, eval-time audit                  | not done | queued, §6                                                                             |
| 12 | Runbook and CHANGELOG                             | not done | both still name the wrong path (`docs/services/taskchampion.md:19`, `CHANGELOG.md:32`) |
| 13 | This report and its harvest                       | done     | §6                                                                                     |

## 4. Mechanism

- sops-nix writes `sops.secrets.<name>` to `/run/secrets/<name>` and `sops.templates.<name>` to `/run/secrets/rendered/<name>` (live `ls`; the repo says the same at `scripts/audit-textfile-tmp.sh:115` and `tests/mock-sops.nix:79`).
- The 2026-12-03 change declared a template named `taskwarrior-sync-config`, then spelled the include as if it were a plain secret.
- Taskwarrior 3 treats an unreadable include as fatal for every command (rc=2). That answers open item 41 of the rotation report ("verify the include fails soft"): it does not.
- Two deploys carried the line (gen-1040, gen-1041) and both exited 0. No check runs `task`.
- No report after 2026-12-03 records the rotation report's three post-deploy checks (§5b there), and its first check, "the fragment exists at `/run/secrets/taskwarrior-sync-config`", could only have failed.

## 5. Work classification

### a) Fully done

- Root cause with file and line, and the live state of both paths (scope line 1, 2, 5).
- Severity: every command, rc=2 (scope line 3).
- The fix proven on a scratch taskrc, including value equality with the fragment (scope line 4).
- The Pi ruled out by eval, not by reading (scope line 10).
- The owner's interim verified live (scope line 11).
- Harvest of this report: 3 queue rows with library twins and 1 library-only row (§6).

### b) Partially done

- **Recovery of `task`.** It works now through the symlink. Open: the tree fix, a deploy, the verification, and removal of the symlink. Effort S.
- **The rotation report's three post-deploy checks.** Run for the first time today: (1) fragment at the named path: failed, the name was wrong; (2) taskrc carries the include and no secret value: passed; (3) `task show sync.encryption_secret` prints the new value: failed until 22:12, passes now. `task sync`: not run.
- **Docs.** `docs/services/taskchampion.md:19` and `CHANGELOG.md:32` still name `/run/secrets/taskwarrior-sync-config` as the fragment's location. Effort S.

### c) Not started

- The tree fix, the post-deploy leg, the eval-time audit, the doc corrections, the deploy with its verification, the removal of the symlink.
- The lesson in `docs/agents/secrets.md` (rides the fix row) and the question how much of it belongs in `AGENTS.md`.
- `task sync` proof, macOS and phone clients, a second sops recipient: carried from the rotation report, untouched.
- An inline annotation of the rotation report, and its other 49 follow-ups.

### d) Totally fucked up

Live state:

1. **`task` was dead for 8 h 37 min** (13:35 to 22:12). It blocked the owner's CLI and would have failed the nightly backup. Root cause known (§4). Mitigation: the symlink, live and unowned.
2. **The defect passed two deploys and a post-deploy battery** (`deploy exited code=0`) without a word about it.
3. **The interim is itself a hazard.** It is a root object under `/run/secrets` that no config owns. It makes a broken config look healthy, so a check that only runs `task` cannot tell the fixed from the unfixed tree until the next reboot. It dies on the next reboot, crash or watchdog reset, and `task` is dead again at a moment nobody watches. When I proposed it I called it harmless and gave no removal step.

My own mistakes this session:

4. **A mis-built equality check.** My first compare ran a line-based `sed` over the whole `task show` output, kept the table header, and printed `DIFF len_task=256 len_file=64`. I caught it only because the length was absurd, and I did not mention it in answer 1. The same slip in the other direction is a false MATCH.
5. **Three shell one-liners misfired.** A `case` body printed instead of running (no `case` keyword); stderr merged into stdout and capped by `head -c 300` swallowed three Pi results; `rc=$?` after a pipeline reported `head`, not `nix`. Two re-runs, about three minutes.
6. **An absence claim without a capture.** Answer 1 said "Nobody ran the three post-deploy checks". I had not searched for a record. It is narrowed in scope line 12.
7. **A wrong hypothesis about the Pi.** I expected rpi3-dns to carry the same dangling include. The eval refuted it before I asserted it. Written down so nobody derives it again.
8. **A proven one-line fix held back for a "do it".** I followed the rule "an approach question gets an explanation first". The owner's standing rule is fix on sight. Cost: one round trip while the CLI was dead and the midnight timer was approaching. It is a judgment call, so it is question 1 in §8.
9. **No session-start probe** (`scripts/session-start-probe.sh`), and **no memory update** when the root cause was found.
10. **A derived number shown as a fact.** "Deploys are refused until about 22:33" rests on the AGENTS.md rule and `last-trip`, not on `deploy.sh`.

### e) What we should improve

1. **A path that config reads is spelled by hand while sops-nix owns where it is written.** Impact: this incident. Fix: interpolate the path (`config.sops.templates.<name>.path`, `osConfig.…` inside HM), and add the eval-time audit of §f.3 so a spelled path that nothing produces fails the eval. Today the rule lives in three comments and no guard.
2. **A report's "post-deploy checks" are a list in a timestamped file.** Impact: the rotation shipped two days later from another session and nothing reminded anybody. Fix: a change that needs verification after deploy lands its post-deploy leg in the same change (the repo's own §16 and §19 pattern), and follow-ups are queued at authoring time (the rotation report queued none of its 50).
3. **The post-deploy battery exits 0 below "Some smoke checks failed"**, with a user CLI fully dead. Fix: the leg of §f.2, and an owner decision whether a failed smoke check should make the exit code non-zero (that changes deploy semantics).
4. **A Taskwarrior `include` is a hard dependency for every command.** Fix: emit it only when the file is guaranteed, which the derived path gives by construction.
5. **An interim workaround needs three lines when it is proposed: what it masks, when it dies, how it is removed.** Fix: the removal row of §f.4 is the mechanism that owns it here.
6. **The backup script writes the export straight into its final name** (`task export > tasks-<stamp>.json`, `taskwarrior.nix:180`). A failed export leaves a zero-byte file that looks like a backup (read, not run). Fix: temp file, `mv` on success.
7. **A verification one-liner needs a known-value control** (an AGENTS.md rule I skipped). Fix: compare one extracted field by hash, never a whole output.
8. **Multi-step probes belong in a script file under `~/.cache`**, not in one-liners of the tool shell: three of mine misfired in one session.
9. **Explain-first against fix-on-sight is unresolved** for questions shaped like "How should we deal with this?" (§8, question 1).

## 6. Harvest ledger

Intake control: 3 queue rows minted, 0 closed. The header's live-failure exception applies (this session handled a live failure). No existing row covers the topic (`rg -i "sync\.encryption|sync-secret|taskwarrior-sync"` over `TODO_LIST.md` and `docs/todo/*.md`: nothing on point).

| Source                            | Disposition           | Destination / reason                                                                                                                                                           |
| --------------------------------- | --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| §f.1 include fix and docs         | new row               | `TODO_LIST.md` services section + `docs/todo/services.md`; premise re-checked 2026-12-06 (`taskwarrior.nix:102`, rc=2 before the symlink)                                      |
| §f.2 post-deploy leg              | new row               | same files; premise re-checked 2026-12-06 (no `task` call in `scripts/`)                                                                                                       |
| §f.3 eval-time audit              | new row               | `TODO_LIST.md` pipeline section + `docs/todo/pipeline.md`; premise re-checked 2026-12-06 (`rg "run/secrets"` over the `*audit*.nix` files: only `sops-key-audit.nix` comments) |
| §f.4 remove the symlink           | new row, library only | `docs/todo/services.md`, `[blocked:user]` (sudo)                                                                                                                               |
| §f.5 deploy and verify            | part of §f.1          | close-out of the fix row; timing is §8 question 2                                                                                                                              |
| §f.6 backup script                | not harvested         | intake cap reached; re-row in the next pass                                                                                                                                    |
| §f.7 annotate the rotation report | not harvested         | ANNOTATE is a separate docs-health pass                                                                                                                                        |
| §f.8 trash the scratch dir        | part of §f.4          | its close-out                                                                                                                                                                  |
| §f.9 to §f.16                     | noticed or carried    | reasons on the items                                                                                                                                                           |

## 7. Next work (f): 16 items, ranked by impact, not padded to 50

| #  | Task                                                                                                                                                                                                                                                                                                                                                                                    | Impact   | Effort  | Category      | State                                                              |
| -- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------- | ------------- | ------------------------------------------------------------------ |
| 1  | **Fix the include path**: emit it from `osConfig.sops.templates."taskwarrior-sync-config".path` (absent on darwin and where the sync server is off); correct `docs/services/taskchampion.md`, add the CHANGELOG entry, add the sops-path rule to `docs/agents/secrets.md`; after the deploy verify `task count` rc=0 and `task show sync.encryption_secret` equals the fragment by hash | Critical | S       | Bug           | queued `[ready]`                                                   |
| 2  | **Post-deploy leg**: run `task rc.verbose=nothing count` as `lars` and assert the include line of the HM taskrc equals the evaluated template path; fixture-test it like the other legs                                                                                                                                                                                                 | Critical | S       | Quality       | queued `[ready]`                                                   |
| 3  | **Eval-time audit**: a `/run/secrets/<name>` or `/run/secrets/rendered/<name>` literal in generated config must match a declared secret or template; negative legs in `scripts/negative-test-lints.sh`                                                                                                                                                                                  | High     | M       | Quality       | queued `[ready]`                                                   |
| 4  | **Remove the interim symlink** once the fix is deployed; if the box reboots first, `task` dies again until it is recreated or the fix deploys                                                                                                                                                                                                                                           | High     | S       | Cleanup       | library `[blocked:user]`                                           |
| 5  | **Deploy the fix and verify**                                                                                                                                                                                                                                                                                                                                                           | Critical | S       | Bug           | rides 1; §8 question 2                                             |
| 6  | **Backup script**: temp file plus `mv`, so a failed export leaves no zero-byte "backup"                                                                                                                                                                                                                                                                                                 | Medium   | S       | Bug           | not harvested (cap)                                                |
| 7  | **Annotate the rotation report** inline: its §5b checks 1 and 3 and its items 23, 32, 41 now have an answer                                                                                                                                                                                                                                                                             | Low      | S       | Documentation | not harvested (separate pass)                                      |
| 8  | **Trash `~/.cache/taskwarrior-include-fix/`** after the fix (scratch taskrc and two nix stderr logs, no secret inside)                                                                                                                                                                                                                                                                  | Low      | S       | Cleanup       | rides 4                                                            |
| 9  | **`deploy exited code=0` below failed smoke checks**: read which checks failed on 2026-12-06 18:36 and decide the exit semantics                                                                                                                                                                                                                                                        | Medium   | S       | Quality       | noticed, not investigated                                          |
| 10 | **`task sync` has never moved data** (0 clients, 0 versions per the rotation report): first real sync proof                                                                                                                                                                                                                                                                             | Medium   | S       | Feature       | carried, not re-verified                                           |
| 11 | **macOS and phone clients have no encryption secret** since 2026-12-03                                                                                                                                                                                                                                                                                                                  | Medium   | M       | Decision      | carried; §8 question 3                                             |
| 12 | **Second sops recipient** for `taskwarrior.yaml` (decryptable only with evo-x2's host key)                                                                                                                                                                                                                                                                                              | Medium   | S       | Decision      | carried from the rotation report §8.3                              |
| 13 | **The rotation report's other 49 follow-ups** were never queued (its own item 34)                                                                                                                                                                                                                                                                                                       | Medium   | S       | Documentation | owned by the NOW row "Run a dedicated unharvested-§f-report sweep" |
| 14 | **`docs/status/README.md` live-pool addenda stopped on 2026-12-01** while 2026-12-06 alone has many reports                                                                                                                                                                                                                                                                             | Low      | S       | Documentation | noticed, not queued                                                |
| 15 | **CI notice in the session banner** (Negative lint tests red)                                                                                                                                                                                                                                                                                                                           | unknown  | unknown | unknown       | not inspected                                                      |
| 16 | **How much of the lesson belongs in `AGENTS.md`** ("prove the path a config reads equals the path sops-nix writes")                                                                                                                                                                                                                                                                     | Low      | S       | Documentation | owner's call; the `docs/agents/secrets.md` part rides 1            |

## 8. Questions I can NOT figure out myself

1. **Fix on sight, or explain first?** For a question like "How should we deal with this?" and a proven, reversible one-line regression fix: should the tree edit land in the same turn as the diagnosis, with only the deploy held for your go, or wait for "do it" as I did? I cannot settle it from the repo: the global AGENTS.md says fix on sight, the harness rule for approach questions says explain first. Your answer decides items like §f.1 for every later session.
2. **When should the fix deploy?** Options: I fire the deploy as soon as the gate allows (the last battery took 55 minutes and parallel sessions are active), or the fix rides the next deploy wave and you recreate the symlink if the box reboots before then. I cannot schedule a production switch on a shared box on my own.
3. **macOS client** (carried from the rotation report §8.2, unanswered): should the MacBook get the new secret by hand, or should `sync.server.url` be stripped from the darwin taskrc so `task sync` cannot run without a secret? The module sets the URL on both platforms and the include on Linux only (read today, nothing run there).

## 9. Not done on purpose

- No code change and no deploy: "wait for instructions".
- `task sync` not run; the symlink not touched.
- The rotation report was not edited (HARVEST never edits its source; annotation is a separate pass).
- No live-pool addendum in `docs/status/README.md`: no gate asks for one and none of the 2026-12-06 reports has one.
- Other sessions' reports were not read.
