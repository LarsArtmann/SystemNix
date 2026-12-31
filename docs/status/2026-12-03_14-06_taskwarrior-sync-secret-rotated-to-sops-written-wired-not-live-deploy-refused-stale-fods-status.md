# Taskwarrior sync encryption secret rotated to sops: written, wired and proven at eval level, NOT live (deploy refused twice by pre-deploy gates)

**Session:** 2026-12-03, roughly 07:00 to 14:06
**HEAD at report time:** `43edc65ba`
**Running system:** still `e713fda` (gen-1039 profile), the generation BEFORE this change

---

## 1. Verdict in one paragraph

`sync.encryption_secret` was the SHA-256 of the fixed string `taskchampion-sync-encryption-systemnix`, committed to this public repo, so anyone with repo access could derive it. It is now a random 64-hex value in a new sops file, rendered by sops-nix as a 0400 taskrc fragment and pulled in through an `include` line, and the old derivation is gone from the tree. The evo-x2 eval passes with the change, the sops gates are green, and the value appears nowhere in git. **It is NOT deployed**: two `nix run .#deploy` attempts were refused by pre-deploy gates (one memory-guard recency, one stale `vendorHash` set that predates this work), so the live `taskrc` still carries the OLD secret and `/run/secrets/taskwarrior-sync-config` does not exist yet.

## 2. What was asked

Owner (after `task show sync.encryption_secret` printed the derived value): make the secret random (once) and not publicly accessible, because the repo is public.

## 3. What was done, with evidence

| #  | Step                                 | State    | Evidence                                                                                                                                                                                                                                                                |
| -- | ------------------------------------ | -------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1  | Read module + client config          | done     | `modules/nixos/services/taskchampion.nix` sets no key (server holds none); the secret lived only in `platforms/common/programs/taskwarrior.nix:42`                                                                                                                      |
| 2  | Checked the blast radius of rotating | done     | `sudo sqlite3` on `/var/lib/taskchampion-sync-server/taskchampion-sync-server.sqlite3`: 0 rows in `clients`, 0 in `versions`; `task count` = 0 locally. Nothing is encrypted with the old value on the server                                                           |
| 3  | Generated + encrypted the new value  | done     | `openssl rand -hex 32` piped straight into `sops -e --filename-override` (public-key path, no sudo, value never on a command line). `platforms/nixos/secrets/taskwarrior.yaml`, mode 0600, `git add -f` (the `secrets*` ignore rule)                                    |
| 4  | Decrypt check                        | done     | `sops -d --extract` with the host age key: 64 chars, all hex, not the old value                                                                                                                                                                                         |
| 5  | Declared secret + template           | done     | `modules/nixos/services/sops.nix`: `mkSecrets "taskwarrior.yaml"` guarded by `svcEnabled "taskchampion-config"`; template `taskwarrior-sync-config` (`lars:users`, 0400) with content `sync.encryption_secret=<placeholder>`                                            |
| 6  | Client include                       | done     | `platforms/common/programs/taskwarrior.nix`: `syncEncryptionSecret` binding and `sync.encryption_secret` key removed; `extraConfig` starts with `include /run/secrets/taskwarrior-sync-config` on Linux only                                                            |
| 7  | evo-x2 toplevel eval                 | done     | green at `a733d913f` (`…evo-x2-27.05.20261201.c555305.drv`) and again at `43edc65ba` after the hash repairs; `nix eval` of the config shows the template (34 chars), the secret (owner `lars`, key name, sopsFile) and the `include` line at the head of `extraConfig`  |
| 8  | Value types                          | done     | `scripts/sops-value-types.sh`: 88 declared keyed secrets in 39 files, 0 not a string (was 87 before this key)                                                                                                                                                           |
| 9  | Leak scan                            | done     | `git grep -F` of the new value: 0 files; `git log --all -S`: 0 commits; `~/.config/task`, `~/.taskrc`, `fish_history`: 0                                                                                                                                                |
| 10 | Formatting                           | done     | `nix fmt -- --fail-on-change` on the two touched `.nix` files: canonical (it reindented the `extraConfig` concatenation)                                                                                                                                                |
| 11 | Docs                                 | done     | runbook `docs/services/taskchampion.md` (new "Encryption secret" bullet under Ops, client-usage bullet rewritten from module truth), `CHANGELOG.md` entry, sops skill file table row. The skill file sits behind the `.crush` symlink and is not tracked from this repo |
| 12 | Deploy attempt 1 (10:28)             | refused  | exit 12: memory-emergency-guard tripped 2058 s earlier, gate needs 60 min                                                                                                                                                                                               |
| 13 | Deploy attempt 2 (11:54)             | refused  | exit 1 after 2790 s: stale `vendorHash` set (below). sops gate green (44 files decrypt, manifest check-mode green); flake check + evo-x2 eval green by then                                                                                                             |
| 14 | In-repo hash repair                  | done     | `scripts/fod-hash-diff.sh <log> --apply`: `buildflow` + `erraudit` in `lib/lars-packages.nix`, `signoz-otel-collector` in `modules/nixos/services/_signoz-packages.nix`. Daemon commit `90bbfd471`                                                                      |
| 15 | Deploy attempt 3 (14:04)             | not mine | a deploy started at 14:04:34 from another session; outcome unknown at report time                                                                                                                                                                                       |

## 4. The deploy blocker (pre-existing, not caused by this change)

The 11:54 battery refused on the go-modules FOD set:

- **Repaired in-repo (3):** `buildflow-67b7f5d`, `erraudit-9e68236`, `signoz-otel-collector-756319c`.
- **NOT repaired (4):** `cqrs-bench`, `project-discovery-daemon`, `tracking-papers`, `admin`. The script reports "no `*.nix` site carries this literal": the hashes live in the upstream flakes (`inputs.go-cqrs-lite`, `inputs.project-discovery-daemon`, ...). The repo rule is fix upstream + re-float, which means commits and pushes in four other repos.
- **NOT repaired (1):** `cv-8cba507-go-modules` reported `NOT REALISED` (output still invalid after the gate's `nix-store --realise`). Not diagnosed.

Same wall is described in three other status reports of today (`…head-not-deployable-fods…`, `…head-undeployable-flake-check-red-eval-red-fods…`, the 12:07 ones). Nobody has repaired the hashes as of `43edc65ba` (`lib/lars-packages.nix` was last touched 12-01 before my repair).

Earlier in the session, between 10:28 and 11:54, another session's `flake.lock` wave (174 lines) also made the evo-x2 eval and `checks.x86_64-linux.nix-email-contract` (`relay.authUsername` missing, `tests/test-nix-email.nix:177`) red. That cleared by 11:54 without my involvement.

## 5. Work classification

### a) Fully done

- Random secret generated, sops-encrypted, decrypt-proven, committed.
- Secret + template declared, guarded on the owning service.
- Client config: old derivation removed, `include` wired, Linux-only.
- Eval proof, value-type audit, leak scan, formatting.
- Runbook, CHANGELOG, skill table.
- Three in-repo stale `vendorHash`es repaired (side finding, needed for any deploy).

### b) Partially done

- **Delivery.** The change exists only in the repo. Steps that need a deploy and are still open:
  1. `/run/secrets/taskwarrior-sync-config` exists, `lars:users 0400`, content is `sync.encryption_secret=` + the new value.
  2. `~/.config/task/home-manager-taskrc` contains the `include` line and neither the old nor the new value.
  3. `task show sync.encryption_secret` prints the new value; `task sync` succeeds.
- **Stale `vendorHash` repair.** 3 of 8 done.
- **macOS client.** Gets the same taskrc WITHOUT the secret include (no sops on darwin), so `task sync` there has no encryption secret until the owner sets it by hand. Not documented outside the runbook bullet.

### c) Not started

- Upstream `vendorHash` fixes for the 4 flakes + `cv` NOT REALISED diagnosis.
- TODO queue rows for the follow-ups (see §7).
- Non-NixOS clients (macOS, any phone) given the new value.

### d) Totally fucked up

- **A 58-minute blind wait.** My first background job was a plain `sleep`-until-window loop with no output; I blocked on it with `wait=true` and reported nothing for an hour. The owner had to ask twice whether the wait was expected.
- **A retry loop that would have cost 46 minutes per failure.** After the 11:54 refusal I armed a poller that re-fired a full deploy every 10 minutes on a green eval, although the eval was green and the blocker was the FOD gate. Killed before the second iteration. Each refused attempt also runs `systemctl reset-failed` (clears the health checker's strike ledgers) and takes 2790 s.
- **CHANGELOG near-miss.** My edit's `old_string` swallowed the head of the next bullet (`- **The pre-commit hook's flake-check skip predicate knows`). Caught in the same step by reading the diff and repaired; the daemon then committed the broken AND fixed states as two commits (`4386ab160`, `a733d913f`), so the intermediate commit has a mangled line.
- **Edits rejected for not reading first.** Three `edit` calls on `docs/services/taskchampion.md` and `CHANGELOG.md` bounced ("must read the file before editing") because I had only `sed`-printed them through bash. Cost one extra round trip each.
- **Did not check deployability before building the change.** HEAD has been undeployable since the 12-02 reports. A 10-second `ls -t docs/status | head` (the documented pre-read) would have told me up front that delivery was blocked, and the first report to the owner could have said so.
- **First deploy attempt was doomed on entry.** I checked PSI, `MemAvailable` and flock holders but not `/var/lib/memory-emergency-guard/last-trip`. The entry gate refused in seconds.

### e) What I should have done better

- Read the status-report pre-read BEFORE promising a deploy; state the blocker in the first answer.
- Background waits: print progress to the log file every cycle and poll it with short `job_output` calls instead of one blocking wait.
- Never loop a deploy: gate on the specific failing check (`scripts/pre-deploy-check.sh --section-11-only`) before firing.
- Check `last-trip` age before every deploy attempt.
- Read files with `view` before `edit`, always.
- Include the whole following line in an `old_string` when inserting before it, or insert after the previous block instead.
- Run `git diff` after every doc edit, before the daemon can commit it.

## 6. What we should improve (system level, from what this session hit)

1. **HEAD was undeployable for over a day and three sessions documented it without fixing it.** Stale `vendorHash` repair is scripted for in-repo literals but the 4 upstream-flake cases have no path except "fix upstream and push". A consumer-shim recipe (overlay the `vendorHash` in `overlays/linux.nix`) exists in history for `taskchampion`; decide whether it is allowed for these four.
2. **A refused deploy costs 46 minutes.** The FOD freshness check (§11) runs after ~20 other checks and realises every uncached FOD. `--section-11-only` exists; a "fast refuse" order (cheap gates first, FOD enumeration last) or a cached verdict per tree stamp would have returned in minutes.
3. **Every refused attempt still clears `failed` state** (already documented 2026-11-29): the reset should happen after the battery, not before the guard-recency re-check. My two attempts each wiped strike ledgers.
4. **`deploy.sh`'s entry gate and my pre-check disagreed**: the guard-trip age is one `cat` away; print it in `scripts/session-start-probe.sh` so an agent sees "deployable in N min" at session start.
5. **Public-derived secrets inventory.** This secret was flagged in archived reports on 2026-04-23, 04-24, 04-25, 04-27, 05-03, 05-05 and in `MASTER_TODO_PLAN` as "P1, BLOCKED on evo-x2" and sat for seven months. `rg 'hashString "sha256"' platforms modules` is a cheap sweep for others of the same class (the `client_id` derivation next to it is fine: it is not a secret).
6. **The runbook's client-usage line had been known-unverified since 2026-10-01** (pipeline row "Verify or strip the taskchampion runbook's client-usage claims"). Rewritten from module truth now; the queue row can be ticked.
7. **The sync server has had 0 clients and 0 versions while `task sync info` says "Success!"** with 0 tasks. Sync "works" but has never moved data. Worth knowing before trusting it as a backup path.

## 7. Next work (ordered, with state)

1. `[ready]` **Deploy HEAD and run the three post-deploy checks in §5b** (fragment exists + perms; taskrc has include and no secret; `task show` + `task sync`). Blocked on the FOD set.
2. `[ready]` **Repair `cqrs-bench` / `project-discovery-daemon` / `tracking-papers` / `admin` vendorHashes**: upstream fix + re-float, or an owner ruling to shim them in `overlays/linux.nix`.
3. `[ready]` **Diagnose `cv-8cba507-go-modules` NOT REALISED** (the gate's `nix-store --realise` returns without producing the output).
4. `[blocked:user]` **Set `sync.encryption_secret` on the macOS taskwarrior by hand** after the deploy (value from `task show` on evo-x2, never into a file in the repo).
5. `[blocked:user]` **Any phone client**: same value, by hand.
6. `[ready]` **Tick the pipeline row** "Verify or strip the taskchampion runbook's client-usage claims" (done by this session's runbook rewrite).
7. `[ready]` **Sweep for other `builtins.hashString`-derived secrets** in `platforms/` and `modules/` (see §6.5).
8. `[decision]` **Is a consumer shim for upstream-flake vendorHashes allowed**, or is upstream-push mandatory? Blocks item 2.
9. `[ready]` **Session-start probe: print guard-trip age** and "deployable in N min" (`scripts/session-start-probe.sh`).
10. `[decision]` **Pre-deploy check order**: move the FOD enumeration to the end, or cache its verdict per tree stamp.
11. `[ready]` **Move `reset-failed` after the battery** in `scripts/deploy.sh:434` (strike-ledger wipe on refused attempts).
12. `[ready]` **Run the 14:04 deploy attempt's log** (`/var/log/systemnix-deploys/2026-12-03_14-04-34.log`) to ground: whose, what outcome.
13. `[ready]` **Fix the mangled intermediate CHANGELOG commit** (`4386ab160`) if anyone bisects docs; otherwise leave (HEAD is correct).
14. `[watch]` **Old derivation string stays in archived reports** under `docs/status/archived/`. Harmless now the old value is dead; the new value must never join it.
15. `[ready]` **Darwin: no encryption secret at all after this change.** Decide: owner-pasted file, or drop taskwarrior sync from the macOS config (the SSD is 90%+ full and the host is rarely on LAN).
16. `[watch]` **Server auth is none**: anyone on LAN can write to the sync endpoint; only forward-auth gates external access. Encryption protects content, not availability.
17. `[ready]` **Register `tasks` in the integration registry** (hand-written vHost + Gatus check; runbook already calls it optional cleanup).
18. `[ready]` **Gatus check for the sync endpoint is connect-only** (`tcp://127.0.0.1:10222`); a functional probe (HTTP status of the sync URL) would catch a half-up server.
19. `[ready]` **`taskwarrior-backup` timer exports to `~/backups/taskwarrior`** with 30-day expiry; confirm it runs after the include change (it shells `task export`, which reads the fragment).
20. `[watch]` **`task sync` with 0 tasks returns "Success!" without creating a server client**: a first real task is the first proof the sync path moves data.
21. `[ready]` **Add the sops file to `docs/agents/secrets.md`** inventory if that file keeps one (I only updated the skill table).
22. `[ready]` **`sops-value-types.sh` count is now 88**: update any doc that quotes 87.
23. `[decision]` **Should `/run/secrets/taskwarrior-sync-config` be `neededForUsers`?** It is read by a user-level CLI at any time, not at activation; fine as is, but confirm after the first reboot that it is rendered before first use.
24. `[watch]` **rpi3-dns**: the secret and template are guarded on `taskchampion-config`, so rpi3 cannot hit the missing placeholder; re-run the standalone rpi3 eval once before its next deploy.
25. `[ready]` **Document the "green eval is not deployable" case in the session-start probe**: HEAD eval green since 11:54 while the FOD gate refuses.
26. `[ready]` **`nix-email-contract` check broke on a lock wave** (`authUsername` missing) and healed on the next wave; add the pattern to the lock-float ceremony's check list.
27. `[ready]` **Status-report naming**: three of today's reports carry `not-built-not-committed-not-deployed-head-undeployable` in the FILE name; the pool greps by title. Cap the name, put state in the header.
28. `[ready]` **Trash at 18G** (pre-deploy WARN): pins extents under every snapshot; `trash-empty` or wait for the 30-day timer.
29. `[ready]` **`check-contact-registry-drift.sh` missing** (WARN on every deploy since it was added): restore or drop the check.
30. `[decision]` **The old secret's lifetime**: seven months of `taskrc` generations in the store still carry it, and `~/.config/task/taskrc` chain-links to the current one. No data was ever encrypted with it (0 versions), so nothing to purge; note it in the leak ledger if one is kept.
31. `[ready]` **`client_id` derivation** uses the same `machineSeed` shape as the removed secret (`lars@x86_64-linux`); confirm the macOS client gets a different id (different username + system), else both hosts share a sync identity.
32. `[ready]` **Post-deploy smoke for this change**: add a `post-deploy-check.sh` leg asserting `/run/secrets/taskwarrior-sync-config` exists and the taskrc has the include (currently nothing checks it).
33. `[ready]` **`scan-history-secrets.sh` pattern for 64-hex sync secrets** cannot be generic (false positives); instead add a gitleaks allowlist check that the sops file is the ONLY place a value matching `taskchampion_sync_encryption_secret` appears.
34. `[ready]` **TODO queue hygiene for this session**: items 1-3, 6, 7, 9-11 need rows in `TODO_LIST.md` + the matching domain library (`services.md` / `pipeline.md`); none were written.
35. `[ready]` **Tombstone**: no plan file was executed, so no marker was needed; the 14:04 deploy by another session may be executing the forgejo-retry plan, check before touching deploy again.
36. `[watch]` **Other sessions edited `modules/nixos/services/sops.nix`** (staged + unstaged at 13:34): my guard block is intact at HEAD, but the file is a shared surface; re-read before the next edit.
37. `[ready]` **Daemon commits swept my work into heuristic commits** (`919b3031a`, `4e6d1e804`, `4386ab160`, `a733d913f`, `90bbfd471`), each mixed with other sessions' files. Not amended (shared batches); the CHANGELOG entry is the readable record.
38. `[ready]` **`docs/agents/data-ownership.md` Tasks row**: still says "TaskChampion sync server = truth"; with 0 versions on the server the truth is currently the local DBs. Correct the row.
39. `[ready]` **CI (`Nix flake check`) was red at session start** (run 47044181847); the pre-commit hook skips the eval on eval-irrelevant diffs, so the tree check is the only gate for daemon commits. Re-run after the lock settles.
40. `[ready]` **Sync-endpoint Gatus alert text** says "task syncing broken" for a connect-only probe on a server with no data; align the wording with what is measured.
41. `[ready]` **Taskwarrior 3 `include` of a 0400 root-of-/run file across a reboot**: `/run/secrets` is tmpfs populated by sops-nix at activation; if activation is refused (exit 4) the fragment is absent and `task` errors on every invocation. Verify the include fails soft (taskwarrior prints a warning) with a local test BEFORE the first refused-activation window hits.
42. `[ready]` **Write the refused-deploy battery output to a per-attempt file the session can grep** instead of re-reading 398 lines: `~/.cache/tcsecret/deploy3.log` exists for this session only.
43. `[ready]` **Make `scripts/fod-hash-diff.sh` say which upstream flake input owns a hash** when it reports "no `*.nix` site" (today that took a manual `rg` through `lars-packages.nix`).
44. `[ready]` **Rotate the `client_id` too?** Not needed (not a secret), but it is derived from the same public seed; if item 31 finds a collision, make it random via sops as well.
45. `[blocked:user]` **Owner: do you want the new value in the password manager** (KeePassXC is configured on this host) so it survives a lost `/etc/ssh/ssh_host_ed25519_key`? The sops file is decryptable ONLY with that host key; losing it loses the secret (and the server's encrypted history with it).
46. `[ready]` **Add `taskwarrior.yaml` to the sops skill's "Encrypted Secret Files" table** was done in the skill FILE, but the file is behind the `.crush` symlink and not tracked from this repo: confirm the target repo has it committed.
47. `[ready]` **Backlog ratchet**: this session minted no queue rows, so no ratchet impact; items 1-3 need them.
48. `[ready]` **`scripts/deploy-when-quiescent.sh`** exists for exactly the wait-then-fire case I hand-rolled; use it next time (it has `--fire` with rc-classified outcomes and a DISARM-LIST).
49. `[decision]` **Should the sync server get `authKey`?** Server-side auth exists in the nixpkgs module; it would close the "anyone on LAN can write" gap in item 16. Owner call: it breaks clients until they carry the key.
50. `[ready]` **Post-deploy, re-run the leak scan** for the new value against `~/.config/task` (the fragment is outside the store, but a future HM change could inline it) and add it to `scan-history-secrets.sh`'s fixture set.

## 8. Questions I can NOT figure out myself

1. **Upstream `vendorHash` repair**: may I commit + push the `got` hashes to the four upstream repos (`go-cqrs-lite`, `project-discovery-daemon`, `tracking-papers`, the `admin` flake) and re-float `flake.lock`, or do you want a consumer shim in `overlays/linux.nix` for now? (I can do either; pushing to other repos is yours to allow.)
2. **macOS + phone**: do you want the new secret on the MacBook and any Android client at all? If yes, where should the value live there (KeePassXC entry, a `~/.config/task/sync-secret` you paste once)? If no, I will strip `sync.server.url` from the darwin taskrc so `task sync` cannot silently run without a secret.
3. **Host-key dependency**: the new secret is decryptable only with evo-x2's SSH host key. Should I add a second age recipient (your personal key) to `.sops.yaml` so a host-key loss does not take the secret (and the server history it protects) with it, or is that already covered by your backup of the host key?

## 9. Not done on purpose

- No history rewrite to remove the old derivation string from archived reports (the value is dead; rewriting is an owner decision).
- No push of anything.
- No `task sync init` or any mutation of the sync server (it is empty; nothing to migrate).
- No deploy retry after 13:34: a deploy started at 14:04 from another session; firing a second one would only bounce on the flock or race that one.
