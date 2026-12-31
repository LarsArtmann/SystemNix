# SEV1 batch continuation 2: PID 302440 attributed to a class by elimination, the #39 ledger corrected, VM suite measured at 9 of 48 built, both research subagents lost to the usage limit, second calm window missed

> **Correction (2026-12-08 13:52, measured):** item 5 of the next-steps list and g.1 below say the fix is "still not live". It was live when this was written: another session's forced deploy switched generation 1042 at 2026-12-07 21:58:49 with the fix in it; the live script `31vgdzpym…-sev1-bridge-check` carries the guard, zero unit failures since the switch, counter climbing. The statement rests on a `/run/current-system` reading taken the day before. Evidence: `2026-12-08_13-52_sev1-bridge-fix-live-in-gen-1042-verified-two-not-live-claims-corrected-stale-deploy-reading-lesson-status-self-review.md`. The owner question "deploy path" is moot.

**Date:** 2026-12-08 11:46 CET · **Host:** evo-x2 · **Task:** `Task-Queue-ID: 000001a24b5a0f5cc4f7bde7d54900000000` (the five-row stability batch closed 2026-12-07 17:07; first continuation reported 22:35; this is the second, after the generic "break it down, execute and verify" instruction) · **Predecessor:** `2026-12-07_22-35_sev1-batch-continuation-…` (landed as `8de8733ba`). Everything below is from this run (2026-12-08 11:03 to 11:46) and the two subagent reports that arrived before it; nothing unrelated was researched.

**Verdict at writing:** item 4 now has an evidence-backed answer at CLASS level: the death-minute llama-server (PID 302440) was neither the llama-chat nor the llama-embeddings service process, and it was at least about ten hours old at the freeze; the manual/unmanaged instance class is what remains. The named unit is not recoverable. No row is edited yet (owner said wait). The VM suite is measured for the first time: 9 of 48 VM tests have a valid output at master, 39 do not. Both research subagents died on the z.ai five-hour usage limit at about 23:30 and were not re-dispatched; I did the forensics from one subagent's surviving tables.

---

## a) FULLY DONE

1. **The 22:35 report, the harvest log on the 11:12 report and its README line are on master** (`8de8733ba`, through the full hook, no bypass: the `infra-health.md` runbook had landed at 21:35 and the link check was green again).
2. **The guard VM test is green on the current tree, proven from the store.** In a clean worktree at master `1e744481b`: `nix build .#checks.x86_64-linux.memory-emergency-guard --no-link` returned rc 0 in 22 s because the output was already valid. Store proof: drv `djkhlm9q…`, `nix-store -q --deriver` of the output `3j9yynrv…` is that same drv, stored build log 2026-12-07 21:18:36 to 21:20:00 CET, 84 s, ends "(finished: cleanup)". Another session executed it, not I. The log carries the scripted `must succeed` and `must fail` lines of the guard scenarios (fastflowlm stop and restore, scrub cancel, btrfs-balance, btrbk-root).
3. **First measured census of the VM suite.** One eval of all 225 check derivation paths at master `1e744481b` (20 min under load), then a store lookup per check. 48 are VM tests (derivation name `vm-test-run-*`). Built, output path valid: `ai-meter-vm`, `architecture-catalog`, `awk-vanished-input`, `boot`, `boot-generation-freshness`, `browser-history`, `kdump-capture-boot`, `memory-emergency-guard`, `sev1-escalation` (9). No valid output (39): `btrbk-rescue`, `buildcache-recovery`, `caddy-auth-patterns`, `caddy-mint`, `crush-daily`, `crush-hot-db`, `cv`, `disko-layout`, `drive-paperless-e2e`, `flm-crash-trigger-pair`, `gatus-patterns`, `guard-scripts`, `hermes`, `hot-db`, `hot-user-caches`, `ksm`, `lib-helpers`, `lsblk-column-names`, `mail-relay`, `memcg-oom-collector`, `miniflux`, `niri-session`, `paperless`, `paperless-gpt`, `paperless-triage`, `pipefail-sigpipe`, `pma-identity`, `pool-recovery`, `port-uniqueness`, `prom-escape-census`, `restic-app-dumps`, `root-prune-guard`, `scrub-guard`, `searxng`, `sed-delimiter`, `system-health-restart-tracking`, `tmp-cleanup`, `upholds-convergence`, `wifi-failover`. Caveat: deriver identity was checked for the guard test only; for the other eight "built" means the output path exists.
4. **Item 4, the forensic result (evidence below in section b.1).** Sources: the subagent's surviving intermediate table (846 journal-shaped lines extracted from 3,811 messages of the boot's window, `~/.cache/tq-000001a24b5a/c1/item4/pids-norm.tsv` and `boot-messages.txt`) and my own reads of the same dump.

## b) PARTIALLY DONE

1. **Item 4 (PID 302440): class-level answer, named unit not recoverable, rows not edited.**

   **Kernel PID counter of boot `7b12c3db`, reconstructed from journaled PIDs in old tool outputs** (`pid_max` is 4194304; each row is a process that was fresh at that second):

   | Journal time                  | PID       | Process            | Note                                          |
   | ----------------------------- | --------- | ------------------ | --------------------------------------------- |
   | 10-31 18:16:19                | 2,973,756 | sev1-bridge-check  |                                               |
   | 10-31 18:19:09                | 3,028,260 | sev1-bridge-check  | about 320 PIDs per second                     |
   | 10-31 20:32:18                | 721,748   | guard-check        | one wrap between 18:19:09 and this line       |
   | 10-31 20:37:48                | 1,059,033 | guard-check        | about 1,022 per second                        |
   | 11-01 about 01:27 to 01:40:12 | 2,944,743 | fstrim             |                                               |
   | 11-02 01:04:21                | 1,544,266 | sudo               | second wrap between 11-01 01:40 and this line |
   | 11-02 01:07:41                | 1,633,453 | mount              | about 445 per second                          |
   | 11-02 01:27:02                | 2,117,368 | llama-chat restart | restart counter 1                             |
   | 11-02 01:40:40                | 2,449,540 | llama-chat restart | the next one                                  |
   | 11-02 01:43:44                | 2,480,960 | guard-check        |                                               |
   | 11-02 01:53:39                | 2,708,378 | guard-check        | third wrap between this line and 11:22:14     |
   | 11-02 11:22:14                | 94,323    | guard-check        |                                               |
   | 11-02 11:24:33                | 145,159   | guard-check        |                                               |
   | 11-02 11:26:58                | 209,778   | guard-check        | the freeze's death minute                     |
   | 11-02 11:27:25                | 230,111   | guard-check        |                                               |
   | 11-02 11:29:29                | 296,068   | guard-check        |                                               |
   | 11-02 11:32:39                | 395,050   | guard-check        | about 400 to 540 per second                   |

   **What follows from it:**
   - **Age.** At 11:26:58 the counter stood at 209,778 and passes 302,440 only at about 11:29:41, so the number 302,440 was last handed out in the previous cycle, in which the counter was already at 1,544,266 at 01:04:21. The process behind `llama-server[302440]` was allocated **before 01:04:21 on 2026-11-02: at least 10 h 22 min old at the freeze** (older is possible, an earlier cycle cannot be excluded).
   - **Not llama-chat (proven).** `llama-chat.service` logged at 01:26:52: "Consumed 31.617s CPU time over 1d 7h 15min 34.592s wall clock time, 32.9G memory peak": the 41.7 GiB instance the kernel killed at 01:26:54 (PID 2872163) had run since **2026-10-31 18:11:17**. Its restarts were PID 2,117,368 (01:27:02) and PID 2,449,540 (01:40:40). Any later restart would carry a higher PID in that cycle or a PID below 209,778 in the last one.
   - **Not llama-embeddings (proven).** Its process at 01:53:03 was PID 2872245 (`ps` elapsed time 1 d 07:42:11, started the same minute as 2872163, killed 03:20:10); at 10:31:38 the bge-m3 embedding server was PID 2,426,997, born in the last cycle, so below 94,323 by 11:22:14 is the only range a later one could have.
   - **The census gap.** A complete `pgrep -af 'llama-server|llama-chat'` at 2026-11-02 01:53:03 (session `f66864fb`, message `1499fc9c`, 8 lines) lists PIDs 360804 (bge-reranker on :8849), 451740 (bge-reranker on :8851), 2449540 (llama-chat), 2541655 and 2541657 (llama-chat-ensure), 2809919 (bge-m3 on :8852), 2872245 (llama-embeddings :8848), 3467883 (bge-m3 on :8854). **PID 302440 is not in it.** So at 01:53:03 no process with that PID had `llama-server` in its command line, although a journal stream tagged `llama-server[302440]` wrote at 11:26:58. Two readings survive: a manual instance whose command line changed, or a writer on a stream that PID 302440 had opened (journald stamps every line of a stdout stream with the PID that opened it, not the writer).
   - **Verdict:** CANNOT ATTRIBUTE to a named unit. PROVEN: not the llama-chat service process, not the llama-embeddings service process, at least ten hours old. By elimination the row's third class is what remains: **the manual/unmanaged instance class.** The census backs that the class is real: three instances on non-module ports (:8851, :8852, :8854, unit-style flags) were alive at 01:53 in the death boot, next to the module's own :8848 and :8849.
   - **Ledger correction (freeze #39):** the 41.7 GiB llama-chat victim was not started by the 01:04:26 re-arm; it had run since 10-31 18:11:17 (a SIGKILL at 18:11:17, restart counter 1, "Started llama.cpp chat server" at 18:20:30). The re-arm's own lines that night name nsfw-classifier, FastFlowLM and the ensure timer.
   - **Not checked:** `/proc` of that boot (gone), a kdump for #39 (none), SigNoz metric retention for `llama_rag_leaked_instances`.
2. **The VM suite:** 9 of 48 built (a.3). I started no test myself: the 20-minute census eval used the calm window, and the storm was back when it ended (11:45: load 251.7 / 221.6 / 180.9, io PSI some avg10 94.85 %).
3. **f.4, bridge freshness:** the shape is fixed by my own reads (mtime composite on `sev1-bridge.prom` emitted as `system_sev1_bridge_metrics_fresh`, two pats on the existing Gatus endpoint, legs in the freshness selftest); the research subagent died and nothing is written.
4. **This report**, landing as one footer commit with its README line.

## c) NOT STARTED

1. Row edits for item 4 (TODO_LIST rows 221 and 3386, both `docs/todo/stability.md` twins): tick with the class-level note, or re-tag from `[ready]` to `[decision]`; and a durable evidence file for the PID timeline (the scratch directory is not a record).
2. The #39 ledger correction in `docs/agents/stability.md`.
3. f.4 implementation.
4. Running the 39 unbuilt VM tests.
5. Deploy, and the post-deploy verification of `sev1-bridge.service` (fix still not live: generation `system-1041` of 2026-12-06).
6. `tq verdict` re-record.

## d) TOTALLY FUCKED UP

1. **Both research subagents died on the usage limit.** Their reports came back with "Usage limit reached for 5 hour. Your limit will reset at 2026-12-08 09:15:00": the forensic one was still writing at 23:30 (last file mtime), the design one's last read was `scripts/negative-test-lints.sh` at 22:35. The forensic one had written its intermediate tables (they carried this report's item 4) but never its FINDINGS file; the design one left nothing. I dispatched long research at the end of a five-hour window, into a storm, and did not re-dispatch after the reset.
2. **Second calm window missed, same mistake as yesterday.** 11:03: load 5.8, io PSI 1.97 %. I fired one 20-minute eval for a census instead of the first unbuilt VM test; at 11:45 the box was at load 251 and PSI 95 %. Yesterday's d.1 named this exact failure and I repeated it with a different justification.
3. **My PID reasoning of 22:35 was wrong in method.** I compared PIDs across wrap cycles without counter data; the data shows this box wraps every few hours under load (three wraps between 10-31 18:19 and 11-02 11:22), so a bare PID comparison means nothing. The corrected table is in b.1.
4. **I handed the subagent a wrong premise:** "the 41.7 GiB llama-chat instance was re-armed at 01:04:26 and OOM-killed 01:26:54" is the #39 ledger's story; systemd's own line says the instance had run for 31 h 15 m. Caught only because I read the 01:26:52 line myself.
5. **A pattern bug in the census classification:** `vm-test-run-*` anchored on a hashed store basename matched nothing and printed two empty lists; fixed with a substring match before any number was quoted.
6. **The commit-msg hook refused my first report commit** (subject 76 characters, limit 72): one extra hook run under load.

## e) WHAT WE SHOULD IMPROVE

1. **A gated VM-test runner, now with numbers:** 39 of 48 VM tests have no valid output at master. Two calm windows in two days were lost to hand-steering. A probe (io PSI below 20 % for 5 minutes), one test per run, stop at the first guard trip. Owner question g.3.
2. **Subagent rules:** start long research at the beginning of a usage window; make the report file a REQUIRED first write that is appended after each step (the tables survived by luck of working style, not by instruction); one `ss -ltn` for the local proxy before dispatch.
3. **Crush DB facts for the runbook** (`docs/agents/stability.md`, Crash Autopsy): `created_at` is in seconds; old sessions' tool outputs hold journal excerpts and `pgrep` censuses of dead boots; query by `created_at` ranges only.
4. **Journald attribution rule for every autopsy:** `_PID` on a stdout stream is the PID that opened the stream. Never equate it with the writer without a census.
5. **Manual llama-server instances are invisible to the leak monitor:** it counts module-owned leaks and journals foreign listeners only on module ports; three instances on :8851, :8852 and :8854 sat outside both. Candidate row: count every `llama-server` whose cgroup is not a known unit.
6. **Correct the ledger at its source** when a committed report's story is disproven: the #39 bullet in `docs/agents/stability.md` still says the re-arm started the 41.7 GiB cold load.
7. **VM-test rot is a measured fact now, not an estimate;** it belongs next to the cadence decision.

## f) NEXT

**Harvest log (at authoring time).** This report mints no row: the owner said wait, and the task's three-row budget is spent. f.4 and f.5 edit rows that exist (the item-4 rows, the #39 ledger bullet). Deliberately NOT HARVESTED: f.10 (manual-instance census, a new row: needs a free budget or an owner nod).

1. **Owner:** deploy path for the bridge fix (rides the guard round-3 wave, or a dedicated forced deploy from a frozen worktree).
2. **Owner:** DISARMED latch semantics (row "How long does an IO-PAUSE DISARMED alert stay latched after a storm?").
3. **Owner:** VM-test cadence (row "Cadence for the VM tests"; 39 of 48 unbuilt at master).
4. Item 4 rows on all four surfaces: replace the BLOCKED note with the class-level verdict (proven exclusions, age, census gap); my proposal is a tick that says "class answered, named unit not recoverable", the alternative is a re-tag to `[decision]`.
5. Commit the PID timeline and the 01:53:03 census as a durable evidence file under `docs/status/tasks/`, cited by the rows.
6. Correct the freeze #39 bullet in `docs/agents/stability.md` (41.7 GiB victim since 10-31 18:11:17).
7. f.4: write the freshness gauge, the two Gatus pats and the selftest legs; tick the row on both surfaces.
8. Run the unbuilt VM tests at the next calm window, one at a time, cheap ones first (`gatus-patterns`, `port-uniqueness`, `tmp-cleanup`, `guard-scripts`), heavy ones last (`cv`, `hermes`, `disko-layout`, `drive-paperless-e2e`).
9. `tq verdict` re-record after the row edits.
10. Post-deploy: `journalctl -u sev1-bridge.service` shows no `Failed with result`, `sev1_bridge_runs_total` keeps climbing.
11. Runbook facts (e.3, e.4) into `docs/agents/stability.md`.
12. Candidate row (e.5): census of manual llama-server instances, and a policy for them under storm.
13. Check deriver identity for the other eight "built" VM tests before citing them as green.
14. CI: `nix-check.yml` is red again (run 48039191411, 10:23 today); the known class is auth or fetch of private inputs; not inspected, not a gate.
15. Remove the worktrees `~/.cache/tq-000001a24b5a/c1/wt` and `c1/vm` when the batch is closed; keep `c1/item4/` until the evidence file of f.5 exists.
16. Sibling row, untouched: "Guard VM-test scenarios for the new IO-PAUSE DISARMED counter" (TODO_LIST row 212).
17. Ratchet: 3588 open queue rows against the 3555 cap (WARN only); net 0 from this continuation.
18. The pre-deploy battery's tree-mutation check versus a committing daemon (16:06 forced deploy, 85 minutes, exit 1): for the deploy sessions.

## g) QUESTIONS FOR THE OWNER

1. **Deploy path for the bridge fix.** In tree since 2026-12-07 15:08, still not live. Ride the guard round-3 wave, or a dedicated `DEPLOY_FORCE_PRESSURE=2` deploy from a frozen worktree sooner? I will not force a deploy on my own.
2. **DISARMED latch semantics.** Should `IO-PAUSE DISARMED` clear when the storm drains, or stay latched until the guard proves it can act again?
3. **VM-test cadence.** With 39 of 48 VM tests lacking a valid output at master: nightly local run, weekly owner-triggered run, or a cheap always-on subset fired by a calm-window gate?

---

**Box state at writing (11:46):** boot `9d597963` (up 5 d 21 h), load 251.7 / 221.6 / 180.9, io PSI some avg10 94.85 %, master `1e744481b` (main tree dirty with foreign edits: `TODO_LIST.md`, `docs/status/README.md`, `docs/todo/services.md`, not mine). No deploy, no systemctl mutation, no push, no row edit; this continuation's writes are `~/.cache/tq-000001a24b5a/c1/` and the two worktrees named in f.15.

**Evidence on disk (session cache, not committed):** `~/.cache/tq-000001a24b5a/c1/`: `item4/pids-norm.tsv` (the 846-line PID table), `item4/boot-messages.txt` (3,811 flattened messages of the boot's window, 9.4 MB), `item4/journal-pids.tsv`, `vm-guard-run1.log` and `vm-guard-buildlog.txt` (the guard VM test's stored log), `vm-census.json`, `vm-census.tsv`, `vm-built.txt`, `vm-unbuilt.txt` (the census of 225 checks).
