# Status and self-review: two Qwen4 brain candidates are on disk, pinned, hash-verified and registered; /data is past its critical rule; the trial is not started

Skeleton committed first at 2026-12-23 17:28 CET on `0de6f13c2`, filled in place. The session was cut for length twice between 17:28 and 19:55; the fill began at 19:58.

**Scope.** One session's work on the owner's instruction of 2026-12-23: put the two candidate builds of the llama-chat brain that the same session's earlier analysis had proposed onto `/data/models/llm` ("download it all"), and account for it. Read at report time unless a time is named: the 26 files of `/data/models/llm/registry.json` against the Hub listings at the pinned revisions (sizes, sha256 of every large file, git blobs of the plain files; the check ran at 13:46, its logs are under `~/.cache/ai-speed-test/brain-candidates-2026-12-23/`), the GGUF headers of both builds (`tools/gguf_inspect.py` of the benchmark repository), `df`, `btrfs filesystem du`, the journal of `llama-chat.service`, the unit journal of the two downloads and of the guard, `git log` and `git show --stat` of the documents this session edited, the two `/data` rules of `_signoz-alerts.nix`, and a `grep` of the two deploy scripts for a `/data` gate. NOT verified: that the live brain serves under the disk load of the downloads and the hashes (no request reached it, so there is nothing to read: its journal has no line between 07:00 and 13:30 and no generation line from 13:30 to 17:24); that the rule `/data Usage Critical (>90%)` delivered a notification (its text and its inputs were read, not SigNoz's alert state); any behaviour of either build (neither was ever loaded); that the router's preset file accepts a `lora` key (not read in llama.cpp's source); the vendor's Ed25519 manifest signature (its key ships in the same repository, so the check would prove little); any snapshot taken after the download (the newest is `data.20261221T2330`, the next is due at 23:30). Everything outside this session's work was not looked at, on the owner's instruction. HEAD at the fill: `07a82bef5` (the skeleton's own commit is `3f6f103ba`).

## a) FULLY DONE

- **The file set was pinned before the first byte.** AtomicChat's tag `v6` is `dbc6fe05b1d4f517c2a7f166f092b7ff91c844fd`; HauhauCS's head read `0750406588815b19857082c9c05c7ba4ba05ce21` at two reads of the same day. The listings (sizes, LFS oids, git oids) are saved in the evidence directory (`atomicchat-tree-v6.json`, `atomicchat-refs.json`, `hauhau-tree.json`, `hauhau-model.json`).
- **Download 1, AtomicChat v6** (transient unit `brain-dl-v6`, `HF_HOME` on `/data`, 07:07:20 to 07:25:13: 17 min 53 s for 28.3 GB, 26.4 MB/s). Shard 1, `28,292,243,744` bytes, sha256 `59f5ab17…`, equal to the Hub's LFS oid; the Repair LoRA `Qwen4-35B-A3B-Uncensored-Repair-LoRA.gguf`, `4,006,208` bytes, `3b7dcd44…`; README (21,389 bytes) blob `dde65c74…` and LICENSE blob `f938136e…`, equal through `git hash-object --no-filters`. Directory `/data/models/llm/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M-v6`.
- **Two hard links stood for a second copy.** Shard 2 and the projector of v6 are the inodes of v1.8's (38548860 and 38548867, link count 2 each), linked after both hashes had matched the Hub (the projector carries one LFS oid in two repositories and the same 899,263,424 weight bytes, `cmp` rc 0). 16.2 GB neither downloaded nor stored.
- **Download 2, HauhauCS Balanced Q5_K_P** (unit `brain-dl-hauhau`, 07:26:40 to 08:10:53: 44 min 13 s for 49.0 GB, 18 MB/s, while a hash read the same disk). The model, `48,097,146,176` bytes, `df554e19…`; its projector, `899,283,872` bytes, `99133a13…`; README blob `f6dd85f7…`, LICENSE blob `f938136e…` (the same Apache text as AtomicChat's), `SHA256SUMS` blob `fcda447c…`, the release manifest blob `40e90418…`. The vendor's own `SHA256SUMS` names the same two sha256 values as the Hub (read at 17:16: two sources agree).
- **The headers say what the files are.** The header and the tensor directory of v6's shard 1 are those of v1.8's shard 1 (`head-diff.txt` is empty). HauhauCS: architecture `qwen4exp`, 912 tensors, 56,376,690,560 parameters, 6.82 bits per weight, 339 tensors `q5_K`, 60 `q6_K`, 155 `q8_0`, 335 `f32`, 23 `bf16`, no imatrix keys; its projector is `f16`, 334 tensors, 446,571,248 parameters.
- **The registry is complete and true.** Two new models with 12 files; the entry of v1.8 Q5_K_M completed to its 5 files (shard 2, the projector, LICENSE and README had been missing from it); the origin of its README identified (blob `23d81852…` is the README at `95e7771c7edd…`, 15,053 bytes; 14,809 bytes at `24ce1079`, 15,933 at tag `v1.8`); the six files that had no hash (the four Bonsai files, shard 1 of IQ2_XS, shard 1 of IQ3_S) hashed before 13:24:01 and matched. The check at 13:46: 7 models, 26 files, 26 sizes equal on disk, 26 hashes verified, 0 that differ from the Hub, 11 git blobs equal on disk (`check-rows.tsv`, `check-blobs.tsv`, `check-hashed.tsv`, `hash-all.txt`). The hashing ran from 07:26:59 to 13:24:01: 117 GB at 5.5 MB/s on average.
- **A space guard ran beside the downloads** from 07:20:47 (`brain-dl-space-guard`: every 20 s, stop both units below 40 GB free). It was proven on a dummy unit before it was trusted, never fired, and ended at its runtime limit at 12:20:47 (`Failed with result 'timeout'`, collected).
- **Three documents carry what was learned**: the llama-chat runbook (`docs/services/llama-chat.md`: daemon commit `276baaa6a`, 14:20, 25 lines added and 3 removed), one bullet in this repository's `AGENTS.md` (line 266, the `systemd-run` expansion trap; daemon commit `5812859c4`, 14:37, one line), and three edits in the benchmark repository's `AGENTS.md` (daemon commit `5621bd5`, 13:53, one file, 3 lines added and 2 removed; unpushed at 13:55, `dprint check` clean). The link check of the living docs passed (`doc-links.log`).
- **The live system was not changed.** No module, no unit of the generation, no deploy; the brain still serves v1.8 Q5_K_M with its projector.

## b) PARTIALLY DONE

- **"Download it all"** is complete for the two builds the analysis proposed. Not on disk: HauhauCS's nine other quants (`IQ2_M`, `IQ3_M`, `IQ3_XS`, `IQ4_XS`, `Q2_K_P`, `Q3_K_P`, `Q4_K_P`, `Q6_K_P`, `Q8_K_P`; their sizes were not read in this pass), AtomicChat's other builds, and the LoRA of 107 MB at the root of the AtomicChat repository that belongs to the stock BF16 model. That reading of "it" was mine; the owner's "we set it later via ." is still open.
- **The registry cannot say which revision a file came from** where a repository serves two builds under one name: the `sources` entry of AtomicChat names `24ce1079…` as the revision its listing was read at, and the revision of the v6 build (`dbc6fe05…`) stands in a note of one file.
- **The registry check is a one-off script in the evidence directory**, not the planned tool (`tools/registry_check.py`, row Q6 of the benchmark repository's TODO). The one-off had two defects of its own on its first run (a row split on a tab that bash dropped, a second read keyed on paths).
- **The daemon's commits carry this session's edits under heuristic messages** (`chore: auto-commit 1 changed file(s) (heuristic)`: three in this repository with the skeleton, one in the benchmark repository). Their contents were read back with `git show --stat`: each holds exactly these lines. They were not amended: the harness forbids a commit without the owner's word.
- **One number in a committed note was wrong**: the benchmark guide said download 1 took "17 minutes (about 28 MB/s)". Measured: 17 min 53 s and 26.4 MB/s; download 2 took 44 min 13 s and 18 MB/s. Corrected in the benchmark guide while this report was written (line 209).

## c) NOT STARTED

- Loading either build. No `llama-server` was started on v6 or on HauhauCS: no trial, no time to `/health`, no memory reading, no bench, no refusal run, no check of the logprobs.
- Wiring a LoRA into the brain: the module's primary preset has no key for one, and the router's preset file was not read for one.
- The two tools the benchmark repository has wanted since 2026-12-09: `tools/registry_check.py` (Q6) and `tools/download_gguf.sh` (Q7).
- The reclaim decisions on `/data` (section d) and the subvolume for `/data/models` (SystemNix#154).
- `MODELS.md` of the benchmark repository: its inventory and its space figures predate both downloads.
- `CHANGELOG.md`, `TODO_LIST.md` and `docs/todo/ai-stack.md` for this session: nothing written (the harvest note at the end).

## d) TOTALLY FUCKED UP

Nothing is broken, nothing is lost, no service was touched. Four things are wrong or at risk, and the first was mine to see at 07:46 and not at 17:20:

- **`/data` is at 94 % used (71 GB free of 1.1 TB), past this repository's own rule `/data Usage Critical (>90%)`.** The rule's text names it "the storage.md watch row's ACTION threshold (reclaim now: /data/docker residue ~15.5G owner-gated, ai-burst attribution, Steam compatdata). Disk-full here kills classifier model loads and flm cold loads mid-read". `/data` read 87 % at 07:07 and 91 % at 07:46: the download crossed the line at about 07:45, on the owner's instruction, with only the benchmark registry's floor in view (`free_space_floor_gb` 150; `/data` is 79 GB under it). This repository's two rules (85 and 90 %) were read for the first time at 17:20, on the owner's status prompt. Whether the alert fired in SigNoz and reached Discord was not read. The deploy scripts do not gate on `/data` (no line of `pre-deploy-check.sh` or `deploy.sh` reads it), so no deploy is blocked by it. The pool that receives the nightly snapshot of `/data` has 10 TB free: tonight's send of the 77.3 GB is no risk there.
- **Near miss 1, caught by the dry run.** The first `hf download --dry-run` would have taken the README, the LICENSE and the LoRA and left the 28 GB shard out: several patterns after one `--include` are read as file names, and the CLI says so in one `UserWarning`. The dry run ran because the benchmark guide records the same trap of 2026-12-09.
- **Near miss 2, caught in three minutes.** The first space guard tested a file under `/run/user/systemd/transient/` that no user unit can see, so it could never have fired. It went live untested at 07:07:20, was proven on a dummy unit at 07:10:03, was replaced at 07:12:02 and corrected again at 07:20:47 (its message printed an empty figure because `systemd-run` expanded a `${…}` word of its own command line).
- **One number is unexplained.** Free space fell by 66 GB between 07:07 and 08:12 (143 GB to 77 GB) for 77.3 GB written. The two directories hold 26.35 GiB and 45.63 GiB exclusive (`btrfs filesystem du`, 17:16), which is the bytes downloaded; the 11 GB between the two figures are not accounted for (a lagging `df`, or something else freed space in the same window). At 12:46 and at 19:55 free space read 71 GB.

## e) WHAT WE SHOULD IMPROVE

1. **One pre-download check for `/data`, shown before the first byte:** free space against this repository's two rules (85 and 90 %) and the benchmark registry's floor (150 GB), the space of the snapshot target, io PSI, and the expected time. Where a rule will be crossed, that is a written decision with the reclaim named, not the floor of another repository quoted alone.
2. **One floor, in one place.** The registry's `free_space_floor_gb` (150 GB, about 86 % of `/data`) and this repository's percent rules say the same thing twice, and nothing reads the registry's.
3. **`/data/models` as a subvolume of its own** (SystemNix#154). `/data` is snapshotted at 23:30 and sent to the pool; from tonight every snapshot of the next 14 days holds today's 77.3 GB and the 43.8 GB of the two quants no unit serves, and a delete frees them only when the last of those snapshots has expired.
4. **A download tool in the benchmark repository** (row Q7): the revision mandatory and in full, a dry run compared with the expected file count, `HF_HOME` on `/data`, sizes and hashes verified, identical oids hard-linked, the registry written. The `--include` trap has bitten on two days now.
5. **`tools/registry_check.py`** (row Q6) with tests: sizes against the disk, sha256 against the LFS oid, git blobs through `--no-filters`, a second read keyed on the inode (hard links are not strangers), the floor.
6. **The registry schema:** a revision per model or per file, and a `hardlink_of` field, since one repository now serves two builds under one name and three directories share two inodes.
7. **A written plan for the trial of a candidate brain:** the scratch unit in the real unit's shape, the prompts, the decision rule, and the rollback (one commit moves the model defaults and their pins).
8. **The `systemd-run` expansion trap belongs where it stops the next agent:** a rule of the `bash-trap-remediation` hook (append `--expand-environment=no` to a `systemd-run … bash -c` line that contains `${`), and the lesson in the crush-config `references/lessons.md`, since it is not this repository's alone.
9. **A status report at the end of the work**, not on request hours later: the first item of section d was readable at 07:46.
10. **Daemon commits with heuristic messages for agent-written documents:** the policy of this tree says amend, the harness says no commit without a word. It needs the owner's ruling once.

## f) Things to get done next (37; the rest of fifty would be invention)

Decision first:

1. Rule on `/data`: authorize a reclaim (the two unserved quants, 43.8 GB; `/data/docker`, about 10 to 15 GB; `gcs-staging`, 24 GB; the previous brain's tree under `/data/ai/models/jan`; the Ollama residue) or accept the critical rule as firing until the trial decides.
2. Read SigNoz for the alert `/data Usage Critical`: since when it fires, and whether Discord got it.
3. Reconcile the 66 GB against the 77.3 GB: a `df` before and after a file of known size on `/data`, and the journal of whatever else wrote there or deleted there between 07:00 and 12:46.
4. Decide the trial's conditions (question 2) and who does the swap if a candidate wins.

The trial:

5. Read the router's preset parser of llama.cpp 1.1.1 for the keys it takes (`lora`, `lora_scaled`, and the others): this decides whether a LoRA on the brain is one preset line or a change of the module.
6. Give the brain a LoRA option of its own (`services.llama-chat.lora`, or a key of the primary preset), with an eval assertion that the file exists beside the model and with negative legs.
7. Trial A, in a scratch unit with the deployed unit's shape: v6 with the Repair LoRA on the iGPU. Does a `qwen4exp` mixture of experts take a LoRA on this build; time to `/health`; memory.
8. Trial B: v6 without the LoRA (the GGUF carries the update of the shared experts alone).
9. Trial C: HauhauCS Q5_K_P, one file of 48.1 GB at 6.82 bits per weight: time to `/health`, memory, decode speed against v1.8.
10. The refusal run with thinking on, through the thinking lens: v1.8, v6 with the LoRA, HauhauCS; the prompts the vendor published and the owner's own agent-style prompts; counted and quoted.
11. The quality gate on the owner's real work: the verdict of paperless-triage (do the logprobs of its gates stay calibrated under each build), the messages of the commit daemon, JSON-mode outputs, the arguments of tool calls.
12. One speed reading per candidate from the journal of the scratch unit (`tokens per second`), prefill and decode.
13. The decision, written with its numbers: adopt, or keep v1.8.
14. On adoption, the swap in one commit: the model defaults of `llama-chat.nix`, the pins in `tests/test-llama-chat-accelerator.nix`, the `llamachat` and `llamathink` legs of `scripts/negative-test-lints.sh`; then a deploy and the catalogue leg that lists the modality `image`.

Store and registry:

15. Reclaim or keep the two unserved quants after the trial (43.8 GB; they share shard 2 by a hard link).
16. `/data/models` as a subvolume (SystemNix#154), with the migration of the files and the paths of the module.
17. The pre-download check of section e, item 1, as a script of this repository, or as the first step of the download tool.
18. `tools/registry_check.py` and its unittest, in the `nix flake check` of the benchmark repository.
19. `tools/download_gguf.sh` and its unittest.
20. The `revision` per model or per file in the registry, and `hardlink_of`; then the entry of v6 and the three hard links.
21. Regenerate `MODELS.md` of the benchmark repository from the registry, or retire it.
22. The TODO of the benchmark repository: Q6 and Q7 stay open; step 5 of Q8 (the hashes) is done and can be ticked; the rows of the trial are to add.
23. Decide about the LoRA of 107 MB at the root of the AtomicChat repository with a stock base (the UD-Q4_K_M of unsloth): the route of the highest fidelity, and one more 35 GB; wanted or not.
24. Look whether a Qwen4 build of the preset the owner used before Qwen4 (HauhauCS Aggressive) exists, and read its card beside the Balanced one.
25. The directories `.cache/huggingface` inside the two model directories (resume metadata, lock files of 0 bytes): keep for a resume or clean, with one sentence in the guide of the registry.
26. The reclaim decisions on `/data` that are the owner's: `/data/docker`, `gcs-staging`, the Ollama residue, the tree of the previous brain; one list with sizes and one answer each.

This repository:

27. `CHANGELOG.md`: one entry for the model store (two builds, 77.3 GB, `/data` at 94 %) and the trap bullet.
28. `TODO_LIST.md` and `docs/todo/ai-stack.md`: the rows of the trial and of the store (at most three new rows a session, on the owner's word).
29. `docs/services/llama-chat.md`: a section "A candidate brain" with the trial plan and its commands, once item 5 is read.
30. `docs/DOMAIN_LANGUAGE.md`: the words of the model store (registry, candidate brain, Repair LoRA, the name of a build).
31. `docs/agents/storage.md`: the usage of `/data` in its table (947 GB used of 1.1 TB, 77.3 GB of them today), and the note that the download of a model is an "ai-burst".
32. The rule for the `systemd-run` expansion in the `bash-trap-remediation` hook, in the crush-config repository, with its live test.
33. The lesson in `references/lessons.md` of the crush-config repository (by a commit there).
34. `scripts/bench-cold-load.sh`: the two candidates as parameters, for a cold-load comparison in the quiet window.
35. `FEATURES.md`: the entry of llama-chat, if it lists the model store.
36. A figure for the free space of `/data` on the Overview beside the figures of the pool and of the root, if none shows it today (the rule exists; the Overview was not read for one).
37. The heuristic commits of this session (`276baaa6a`, `5812859c4`, `3f6f103ba` here; `5621bd5` in the benchmark repository): leave, or amend under the daemon-pause lease on the owner's word.

## g) Three questions I can not answer myself

1. **`/data` is past the critical rule by today's 77.3 GB.** Which reclaim do you authorize now: the two unserved quants (IQ2_XS and IQ3_S, 43.8 GB, in the preset of no unit), `/data/docker` (about 10 to 15 GB), `gcs-staging` (24 GB), the tree of the previous brain, or none of them (the rule stays firing until the trial decides)?
2. **The conditions of the trial.** May a scratch unit load a candidate on the live iGPU beside the running brain (the brain pins about 32 GiB of GTT when it is loaded, and a candidate is another 44 to 48 GB), or do you want it only in a quiet window, with the unit of the brain stopped by you?
3. **Where the tooling and the records go, and whether I may harvest.** The download tool and the registry check: in `tools/` of the benchmark repository (its directive of 2026-12-09) or here? And may section f of this report go into `TODO_LIST.md` and `docs/todo/ai-stack.md` (at most three new rows), with the heuristic commits of this session amended into real messages under the lease?

## Self-review: what I forgot, what I could have done better, what I can still improve

**Forgotten, and found while this report was written:**

- This repository's own rules for `/data`. One floor was known (that of the benchmark registry) and reported against at 13:55; the tree that owns the same disk was not grepped for its rule. The alert's text had the action ready ("reclaim now") and went unread for ten hours.
- The target of the snapshots. `/data` is sent to the pool nightly; the pool's space was read at 17:16 (10 TB free, no risk), after the fact.
- The live brain. Two downloads and six hours of hashing on the disk the brain reads from, and no check of what they did to it. The honest result is that there is nothing to read: no request reached the brain under that load. A claim of health would have been false; the check belonged in the plan all the same.
- The vendor's `SHA256SUMS` as a second source for the two hashes (read at 17:16: equal).
- The report itself: the work ended at 13:55, and the owner had to ask for it.
- Lesson 9 of the 12-09 report of the benchmark repository (state disk pressure and expected time before starting): the pressure had been stated in the analysis before the owner's decision; the visible line before the launch was not written.
- The rate: "17 minutes, about 28 MB/s" rounded a number that had been measured to the second.

**Could have done better:**

- The order of check and claim in the runbook. A sentence said the preset of the module "cannot pass" `--lora`; the module was read afterwards and the claim was too strong (the preset of an extra model takes free keys). Corrected within minutes. Read first, then write.
- The guard went live untested and failed its first test three minutes later. A guard is proven before it guards.
- The first `hf download` line had the wrong form of `--include`. The help text that had been read did not say "one pattern per flag", and the rest was assumed. The dry run saved half an hour of waiting for a shard that never came.
- One `echo rc=${PIPESTATUS[0]}` in the tool shell, a known trap of this environment (the remediation line of the hook named it).
- The check loop split one registry row wrongly on its first run and printed a false mismatch for a row that was right; it was read as the script's fault and the file was read directly before anything was believed. The rewritten loop keys its second read on paths, which called the two hard links strangers (true by path, false by inode).
- Four tool calls between 07:12 and 07:20 went into the empty figure of a guard's message while a download ran. The cause was a real trap and is written down; the priority was wrong.
- The registry check stayed a script of the moment. The planned tool would have carried the two defects as tests.

**Can still improve:** items 4 to 9 of section e are mine to do on a word; the trial plan (item 7) most of all, because "we set it later via ." has no plan behind it yet.

## What I noticed and did not research

- This tree is busy: three daemon commits touched `AGENTS.md` between 14:20 and 14:37, one of them this session's (`5812859c4`); `f3ed7b720` (14:20, three lines) is another session's.
- Another session wrote four reports of its "five-task window" today (12:05, 12:51, 15:05, 16:38), each a re-verification of the one before, and one report of the deploy of 2026-12-22 at 17:25.
- The journal of the brain shows a request that waited for the model's load from 00:57 to 01:00 today and was cancelled ("request cancelled while waiting for model"), hours before this session's first download.
- The newest snapshot of `/data` is of 2026-12-21; none of 2026-12-22 is in the listing.
- A child `llama-server` of the brain (pid 190977) exists while the journal shows no generation since 13:30.

## Harvest note

Section f was deliberately not harvested into `TODO_LIST.md` and `docs/todo/ai-stack.md` at authoring time: the owner's prompt asked for a report and a wait, the intake rule of the queue allows at most three new rows a session, and question 3 asks where the rows belong. On the answer they go in, with this report as their source.

## Evidence

- `/data/models/llm/registry.json` (7 models, 26 files) and the two directories named in section a.
- `~/.cache/ai-speed-test/brain-candidates-2026-12-23/`: the listings of the Hub at the pinned revisions, the inspections of the headers (`head-*.txt`, `head-diff.txt`, `mmproj-diff.txt`), the hash pass (`hash-1.log` to `hash-4.log`, `hash-all.txt`), the registry check (`check-rows.tsv`, `check-blobs.tsv`, `check-hashed.tsv`), the log of the guard (`guard.log`) and `doc-links.log`. The directory is on `~/.cache`, outside every snapshot and every backup: what must survive goes into the tree with the rows of section f.
- The unit journal: `brain-dl-v6.service` (17 min 58 s of wall clock, a memory peak of 11.7 GB) and `brain-dl-hauhau.service` (45 min 41 s, 9.6 GB).
- The rules: `modules/nixos/services/_signoz-alerts.nix`, lines 116 to 128.
