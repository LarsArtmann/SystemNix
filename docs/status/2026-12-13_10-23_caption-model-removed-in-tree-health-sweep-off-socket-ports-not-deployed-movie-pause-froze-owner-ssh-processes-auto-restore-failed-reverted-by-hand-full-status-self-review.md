# Caption model removed and the health sweep kept off socket ports: in tree, proven, not deployed; the movie pause froze the owner's own SSH processes and its auto-restore failed, reverted by hand: full status and self-review

**Written:** 2026-12-13 10:23 CET (Sunday), HEAD `08ac29cb4` (shared tree clean at 10:23, before this report and its harvest notes).
**Order in force:** status now, then wait for instructions. Nothing is deployed by me. No background job of mine is running. The pause of 06:33 is fully reverted (0 of 98 processes frozen at 09:57).
**Later reading (2026-12-13 11:21 CET):** 26 of those 98 processes are stopped again, and the storm paused for about half an hour and returned (stall level 39 % at 11:21). See the last section. Nothing else changed: nothing deployed, no commit by me.
**Session:** 04:14 to 10:23, resumed after an interrupted session that had worked from about 00:50 to 05:25. Owner asks in order: finish "get rid of the outdated cap" and "why can't all be on Qwen4?"; at about 06:20 "forget it all ... FIX IT! NOW!" (a movie, the disk near 100 %); at 09:57 the standing "read, understand, execute, verify" instruction; this report.

## Scope line (read this first)

**Verified in this session (fresh commands):**

| Fact | Command or artifact | Reading |
| --- | --- | --- |
| Time, HEAD | `date`, `git rev-parse --short HEAD` | 2026-12-13 10:23:22 CET, `08ac29cb4`, no dirty file |
| Running system | `readlink /run/current-system`, `/nix/var/nix/profiles/system` | `gwmrnh4fgqqsmk4rpb99bslniwxg6z16` (same store path at 06:40 and 10:23), profile `system-1046-link`, also the newest generation by number |
| Box at report time | `/proc/pressure/io`, `/proc/loadavg`, `/proc/meminfo` | io PSI some avg10 67.8 %, avg60 75.2 %; load 87.2; MemAvailable 51.7 GB; SwapFree 41.9 GB of 65.0 GB |
| What moved bytes at 06:21 | cgroup `io.stat` delta over 4 s, no journal | 646 MB read per 4 s; `sshd.service` 56 MB read and 273 MB written (12 node, 11 linters, 8 sshd sessions), `projects-management-automation.service` 214 MB read (go link), three nix evals, the weekly restore drill |
| What moved bytes at 10:13 | same probe | 818 MB read per 4 s; 60 `crush`, 28 `golangci-lint`, 5 `link` processes; `sshd.service` 120 MB and three `session-*.scope` another 218 MB |
| Relief, step 1 (06:28:15) | `io-relief.sh apply`, log `~/.cache/io-now/relief-20261213-062815.log` | 26 processes boosted (20 helium, 3 niri, pipewire, pipewire-pulse, wireplumber: best-effort 0, nice -10), 104 demoted (idle class, nice 19) |
| Relief, step 2 (about 06:29) | `systemctl stop forgejo-restore-drill.service` | stopped; its timer (`OnCalendar=Sun *-*-* 06:00:00`) next fires next Sunday |
| Relief, step 3 (about 06:33) | `io-relief.sh pause` | 98 processes SIGSTOPped: 31 crush, 12 linters, 12 node builds, 8 sshd sessions, the auto-commit daemon's tree, the pool client |
| Effect | `/proc/pressure/io`, `/proc/loadavg` | avg10 82.7 % at 06:21:51, 60.7 % at 06:34:15, 17.0 % at 06:38:36, 6.7 % at 06:40:08; load 78, 52, 8.3, 11.6 |
| Auto-restore (09:29:35) | `journalctl -u io-relief-revert.service` | "resumed 0 processes", "restored priorities of 0 processes" |
| Manual restore (about 09:55) | `io-relief.sh <log> revert` by hand | "resumed 84 processes", "restored priorities of 88 processes"; 0 of 98 in state T afterwards; 0 demoted processes left in the idle class; 0 mismatches between live boosted processes and their logged originals |
| Sweep script, old and new | built derivations, `for pair in` line of each | candidates 99 to 95; removed: `llama-chat=8850`, `llama-vlm-cap=8128`, `llama-vlm-cap-backend=8138`, `llama-vlm-e4b=8127`; nothing added |
| New sweep script, run once | built script at 05:11:54 as user lars | rc 0 in 13 s, no drift line, 0 `llama-vlm-e4b@` or `llama-chat@` bridge instance and 0 socket start in the journal afterwards |
| Journal of the 22:03 boot | `journalctl --since "2026-12-12 22:00"` | 6 bridge instances in that boot, all closed between 22:20:16 and 22:20:37 after 1.06 to 1.08 s with 615 bytes in; `llama-vlm-e4b.service` read 8.4G in 1 h 04 min, `llama-vlm-cap.service` 9G in 2 h 04 min; 12 further guard trips to 04:00, none paused anything |
| visionreviewd passes | `journalctl -u visionreviewd.service`, whole retention | 1089 passes, every one `views=0`, oldest entry 2026-12-05 18:21 |
| Live daemon config | `/etc/visionreviewd/config.json` | model `nsfwcaption-qwen3-vl-8b-v3`, `:8128`, `healthGate.enabled=false`, timeout 12m |
| Daemon request shape | upstream source at the locked rev `d0472a3e` | `internal/reviewd/reviewer.go` builds its agents without an output limit; the health gate is on unless disabled and probes `/v1/models` before every pass |
| Socket census | `nix eval` of `config.systemd.sockets` on the patched tree | Accept=true: `llama-chat` on 8850, `llama-vlm-e4b` on 8127; `cups` 631 is Accept=false and not in the registry; the rest are unix sockets |
| Negative legs | `CASES=healthsweep,healthsweep-control bash scripts/negative-test-lints.sh` in the worktree, 08:59 to 09:50 | 3 passed, 0 failed: filter dropped and socket port list emptied each fail the evo-x2 eval with the assertion's text; the comment-only control stays green |
| Guard | `nix run .#guard-sim -- host`, `-- --units host` | 14 of 14 scenarios PASS, 4 of 4 unit legs PASS |
| Lints (worktree at `56d295a12` plus the patch) | `nix build` of `checks.x86_64-linux.statix`, `.deadnix`, `.nix-import-lint` | statix and deadnix rc 0; nix-import-lint FAIL on two foreign findings (section d) |
| Proof on current master | worktree `~/.cache/vlm-cap/wt3` at `89f5b3a8b`, three-way apply clean, one `nix eval --json` of five toplevels and the artefacts, 10:05, 5 min 30 s at idle priority | rc 0: evo-x2, rpi3-dns, kaby, broadwell, the darwin toplevel; units `llama-vlm-e4b`, `llama-vlm-e4b-idle`, `llama-vlm-e4b@`; one socket; no cap in the guard's patterns; config `gemma-4-e4b-uncensored` on `:8127`; `--alias` on the e4b command line; both script derivations build |
| Port to the shared tree | `git apply` of the resolved patch at `89f5b3a8b`, `nix-instantiate --parse` in the same command | rc 0, 9 Nix files parse; 22 files byte-identical to the proof, `flake/parts/apps.nix` different only by another session's broadwell hunk at lines 188 to 196 |
| Landed | `git log -1 -- <file>`, `git show HEAD:<file>` | carried by the daemon's heuristic commits `9560f572c`, `523ac59e0`, `ec2182ea4`, `3e14dbd8f`, `b3933acdd`, `893229175`, `bd9c560bf`, `d13017ba9`, `f68828866`, `a2b1e670a`, `2003fcb67`, `08ac29cb4`; HEAD holds the alias, no `llama-vlm-cap` in `lib/ports.nix`, three sweep legs |
| Doc gates (ported tree) | `scripts/check-todo-system.sh`, `scripts/check-doc-links.sh` | both rc 0 |

**NOT verified:**

- That anything of this change is live. Generation 1046 still runs the caption server and the old sweep; nothing was deployed.
- That the movie played smoothly. I never measured the player; my one attempt to list audio sinks named a `pactl` path that does not exist.
- A review made with the e4b model. No request has gone from visionreviewd to e4b. The re-point is wired, not exercised.
- The evo-x2 toplevel of the shared tree after the port. The proof ran in a second worktree at the same commit; the shared files are byte-identical, plus one foreign hunk in `flake/parts/apps.nix`.
- `checks.x86_64-linux.features-drift` and `.doc-counts`, which read `FEATURES.md` and `CHANGELOG.md`. I was about to build them when the report was requested.
- `nix flake check --no-build --all-systems` for this change. The pre-commit hook never saw it: the daemon commits with `--no-verify`.
- Per-device disk utilisation. Three of my own parsers were wrong; this report has pressure and byte counts, no "nvme0n1 at 97 %" reading.
- What cut off the deploy attempt `2026-12-13_06-21-15.log` (another session's watcher): its log ends inside check 11, I found no exit line and no deploy process afterwards.
- The sweep's trigger times of 2026-12-12 (22:18:20 to 22:18:54, the llama-chat socket at 22:18:26). They come from the interrupted part of the session and were not re-read after 04:14.
- `hermes-perms-heal`: diagnosed before the interruption, not touched, not re-measured.
- The two `nix-import-lint` findings. One read only: `platforms/nixos/secrets/netbird-rpi3.yaml` is neither on disk nor tracked, `.gitignore:145` (`secrets*`) covers it, and `platforms/nixos/rpi3/default.nix` has named it since `0437ad6a0`.

## Short answers

| Question | Answer |
| --- | --- |
| What did I forget? | (1) The session-start probe and the NOW block: AGENTS.md asks for both at session start; I ran neither after the resume at 04:14. (2) That SSH sessions on this box are not only the fleet's: the owner's own `sudo btop` sat in the same cgroup, and my pause froze it for three hours and twenty minutes. (3) The PATH: a transient unit has none, the script I armed as the auto-restore named `cat` without a path, and AGENTS.md documents exactly this trap. (4) To answer "why can't all be on Qwen4?" when it was asked; I carried it through two final answers without writing it down. (5) A sentence I had written into a runbook ("nothing sent it an inference after 2026-09-18/19") was unproven; I caught it before the commit. |
| What could I have done better? | Pause by ownership and by the absence of a terminal, never by cgroup name. Run the revert once as a dry run right after the pause, before arming a timer on it. Measure the disk per device instead of trusting pressure alone. Run the idle-priority evals in a calm window: three negative legs took 51 minutes inside the storm against about six outside it. |
| What can I still improve? | A real quiet mode in the repo (pause the fleet for N hours, leave the owner's terminals alone, restore by itself, proven by a selftest). A cap on the pool while the desktop is in use. A home-manager rendered `fleet-review` config so the model id cannot drift from the system config. A lint for todo rows and runbooks that name units which no longer exist. |

## a) FULLY DONE

| # | What | Evidence |
| --- | --- | --- |
| 1 | The health hub's drift sweep no longer connects to a port a systemd socket unit listens on. The candidate filter and a separately spelled tripwire live in `modules/nixos/services/health-dashboard.nix`; the tripwire reads the script's own input and the socket units again, through no shared helper. | Three negative legs green (scope line); proof at `89f5b3a8b`: the assertion passes on evo-x2; the built script lost exactly the four socket pairs; one live run at 05:11:54 started nothing |
| 2 | The caption server is removed: `services.llama-vlm.servers.cap`, ports 8128 and 8138, the two app rows, the status script entry, the guard's dead pattern. | `lib/ports.nix` at HEAD has no `llama-vlm-cap`; units at `89f5b3a8b` plus patch: e4b only; guard-sim 14 of 14 and 4 of 4 |
| 3 | visionreviewd points at the remaining server under one shared id: `visionreviewdModel = "gemma-4-e4b-uncensored"` feeds both `/etc/visionreviewd/config.json` and the server's `--alias`. | Rendered config and e4b command line read back from the proof |
| 4 | Docs follow the code: `README.md` row, `FEATURES.md` row, `CHANGELOG.md` entry, runbooks `visionreviewd.md` (new "Model" section), `health-dashboard.md`, `llama-rag.md`, `llama-chat.md`, `paperless.md`, `ai-models.md`; stale comments in `flake.nix`, `lib/ports.nix`, `visionreviewd.nix`, `paperless-gpt.nix`, `llama-vlm.nix`, `memory-emergency-guard.nix`. | Formatter gate rc 0 on all 23 files, in the worktree and in the port |
| 5 | Eight todo rows whose premise was the caption server were corrected in place, each still one physical line: `docs/todo/ai-stack.md` 48, 142, 216, 220; `docs/todo/services.md` 83, 230 (leg 5), 760; `docs/todo/stability.md` 61, 67. | `scripts/check-todo-system.sh` rc 0 |
| 6 | All of it is in master. | Twelve heuristic commits of the auto-commit daemon, `9560f572c` to `08ac29cb4` |
| 7 | The disk pressure during the movie was removed within 12 minutes: stall level 84 % to 7 %, load 88 to 11. | Scope line, "Effect" |
| 8 | The pause is fully undone. | 0 frozen, 0 idle, 0 priority mismatches at 09:57 |
| 9 | "Why can't all be on Qwen4?" is answered from re-read facts (section e, item 1) and written into the open decision row `docs/todo/ai-stack.md:35`. | `mmproj-Qwen4-35B-A3B-F16.gguf` 899,283,104 bytes on disk; zero `mmproj` matches in `modules/nixos/services/llama-chat.nix` at HEAD |

## b) PARTIALLY DONE

| # | What works now | What remains open | Blocker | Effort |
| --- | --- | --- | --- | --- |
| 1 | The removal and the sweep fix are in tree and proven at `89f5b3a8b`. | The deploy, then its verification: no `llama-vlm-cap` unit, nothing on 8128 and 8138, the config names the alias and `GET :8127/v1/models` lists it, no bridge instance after a sweep run, no vision load 15 minutes after the next boot (`docs/todo/services.md:230` leg 5, `docs/todo/ai-stack.md:216` and `220`). | The box: io PSI avg60 75 % at report time, every gate shut. And timing: a deploy restarts services and builds for a long while; I did not want that to land on a movie. | M |
| 2 | visionreviewd is wired to e4b. | One real review with that model, read back from a review file. | The daemon still finds no screenshot (its `DynamicUser` cannot traverse the home directory); e4b needs an output budget above its thinking and the daemon sends none, which leaves it open. Review quality is unmeasured. | M |
| 3 | The system config names e4b. | `~/.config/visionreviewd/websites.json` (the monthly user-level `fleet-review`) still names the caption model on `:8128`. | Must change with the deploy, not before. Harvested: new row `docs/todo/ai-stack.md:222`. | S |
| 4 | The IO relief worked by hand. | It is four ad-hoc scripts under `~/.cache/io-now/`, not a repo tool, without a selftest; the PATH fix exists only in that copy. | Decision item: is a quiet mode wanted at all (section e). | S to M |
| 5 | The IO storm's causes are named: boot-time vision loads (fixed in tree), the agent pool, the auto-commit daemon's builds. | A durable fix for the pool's load. | Owner decision, row `docs/todo/stability.md:20` since 2026-10-30. | M |
| 6 | `hermes-perms-heal` was diagnosed before the interruption: it walks all of `/home/hermes` for about 20 minutes on every hermes restart. | Unchanged. | Existing row `docs/todo/services.md:800`. | M |

## c) NOT STARTED

| # | What is planned | Why not | Still wanted? |
| --- | --- | --- | --- |
| 1 | Vision on the chat brain: a projector option in `services.llama-chat`, one soak with an image, then e4b can go too. | Owner decision (row `docs/todo/ai-stack.md:35`); needs a 43.65 GB cold load in a calm window. | Owner's call |
| 2 | Trash the 9.9 GB of caption weights. | Only after no kept generation names them. | Yes, low urgency: new row `docs/todo/ai-stack.md:221` |
| 3 | The full flake walk over this change. | The hook skipped it (daemon commits with `--no-verify`); 17 to 25 minutes of evaluation that I did not want to add to the storm. | Yes, with the deploy |
| 4 | The two doc checks that read `FEATURES.md` and `CHANGELOG.md`. | Interrupted by the report request. | Yes, minutes |
| 5 | A repo tool for "quiet mode". | Not decided. | Owner's call |
| 6 | The upstream activation template in `vision-review-agent` still names the caption model on `:8128`. | Other repo; its standalone default may still be that port. Not read. | Unclear |
| 7 | The other session's draft in `~/.cache/vision-fix/wt2` (daemon retired, reviewer through ai-meter, projector option; never evaluated). | Not mine. It still routes the reviewer to `:8128`; noted in `docs/todo/ai-stack.md:220`. | That session's |
| 8 | Re-ranking the NOW block and the session-start probe. | Forgot them. | Yes, next session start |

## d) TOTALLY FUCKED UP

| # | What | Severity | Root cause | Mitigation |
| --- | --- | --- | --- | --- |
| 1 | My pause froze the owner's own processes: `sudo btop` twice and `btop`, and processes I could not attribute (a `gortex` daemon, a `crush` session, a python process of `anime-comic-pipeline`). They sat stopped from about 06:33 to about 09:55. | User-facing: a monitor the owner had open hung for three hours and twenty minutes. | I treated every process in the `sshd.service` cgroup as a fleet agent. I did not check for a terminal or for ownership. | Reverted by hand. Frozen builds may still fail on their own timeouts when they resumed; the queue re-runs those. |
| 2 | The auto-restore I announced for 09:29 resumed 0 of 98 processes and restored 0 priorities. | The pause outlived its window by 26 minutes. | The script called `cat`, `tr` and `awk` by bare name; a transient unit has no PATH, so every liveness check came back empty and every line was skipped as "gone". AGENTS.md documents the trap (APFS section). I never ran the revert once before arming the timer on it. | PATH exported in the ad-hoc script; revert done by hand; verified 0 frozen, 0 idle, 0 mismatches. |
| 3 | The first relief step bought nothing. After 104 processes went to the idle disk class, `sshd.service` still read 320 MB per 5 s and the stall level stayed near 80 %. | Twenty minutes of the movie lost to a measure that could not work. | On this box (BFQ on NVMe) the IO priority class did not throttle anyone; I assumed it would and measured only afterwards. | The SIGSTOP at 06:33 is what worked. Lesson: on this box the lever is demand, not priority. |
| 4 | The storm is back, as designed. At 10:13: stall level avg60 75 %, load 87 to 120, 60 agent processes, 28 linters, 5 linkers, 818 MB read per 4 s. | The owner's original complaint is unresolved. | The pool's concurrency on the desktop box; the guard cannot pause any of it (the parent slice ranks as the top mover, `docs/todo/stability.md:567`). | None beyond the pause. Owner decision open since 2026-10-30. |
| 5 | Until a deploy lands, every boot still cold-loads both vision models 15 minutes in. | The 2026-12-12 boot storm repeats on the next reboot. | In tree, not live. | The deploy. |
| 6 | `checks.x86_64-linux.nix-import-lint` is red on master: two dangling references to `platforms/nixos/secrets/netbird-rpi3.yaml` (`NIL005`, lines 351 and 356 of `platforms/nixos/rpi3/default.nix`). | The tree check is no gate for anyone until it is green. | Not mine: the Pi's netbird wiring names a secret that does not exist yet. | Already queued by another session: `docs/todo/pipeline.md:1339`. Not harvested again. |
| 7 | Two sentences I wrote into docs were wrong until I re-read them: "nothing sent it an inference after the ad-hoc Immich audit sessions of 2026-09-18/19" (the journal only proves `views=0` since 2026-12-03) and "E4B needs max_tokens >= 2500" (measured: 80 returns empty, 3000 returns the description). | Would have been false claims in runbooks. | Writing from the interrupted session's summary instead of from the evidence. | Both replaced before the commit. |
| 8 | The control leg inherited from the interrupted session matched nothing (a sed pattern I had built with `\(` as a literal parenthesis; in a sed BRE it opens a group). | The harness reports that as a harness bug, so nothing was silently green. | Mine, twice: I then "fixed" it to another pattern that was one character short. | Final pattern with bare parentheses; leg green at 09:50. |

## e) WHAT WE SHOULD IMPROVE

| # | What is suboptimal | Impact | Suggested fix |
| --- | --- | --- | --- |
| 1 | Vision needs two servers because the chat brain is mounted text-only. "All on Qwen4" needs three things: the projector option in `services.llama-chat` (the file `mmproj-Qwen4-35B-A3B-F16.gguf`, 0.90 GB, sits beside the shards, mounted by no unit; the module has no such option, the unevaluated draft in `~/.cache/vision-fix/wt2` has one); one soak with an image on llama.cpp 1.1.1 (nobody has run one here; the vendor states vision quality with the edited weights still needs testing; 43.65 GB cold load, so about 45 GiB free); and a decision on the single model slot (`--models-max 1`, because GTT is not charged to `MemoryMax`): a review pass would hold the only slot or be swapped by chat traffic. A vision-triggered cold start would then read 43.65 GB instead of 9 GB. | Two idle-unloaded vision servers, 18 GB read on every boot until this change is live | Decide in row `docs/todo/ai-stack.md:35`. My recommendation: mount the projector on the chat brain, soak once, point the reviewer at the chat model, then delete e4b. |
| 2 | There is no safe, fast way to quiet the box for the person sitting at it. Today that was twenty minutes of ad-hoc scripting with two mistakes. | Every future "I am watching something" costs the same | A repo script (pause the pool client and its sessions by ownership and by "no terminal", never the owner's; restore by itself; selftest on a transient unit; PATH exported). |
| 3 | Disk and CPU priority is not a lever on this box. | Time spent on it is wasted | Say so where sessions look first (AGENTS.md, session discipline). |
| 4 | The pool runs 60 agents and 28 linters at once on the desktop machine. | Stall levels of 75 to 85 %, load over 100, the freezes in `docs/agents/stability.md` | The decision in `docs/todo/stability.md:20`; my data point is appended there. |
| 5 | The guard's zone-6 selection cannot see a driver when the parent slice ranks first. | Every trip of the last day paused nothing | `docs/todo/stability.md:567` |
| 6 | The reviewer's model id lives twice: in the system config and in an unmanaged file in the home directory. | They drift whenever the model changes | Render `~/.config/visionreviewd/websites.json` from home manager from the same alias. |
| 7 | Runbooks and todo rows kept naming a unit after it was gone; I corrected five rows by hand. | Stale verify commands send the next session after units that do not exist | A lint: a row or runbook that names `*.service`, `*.socket` or `@` units must name units the tree still defines, or carry a date. |
| 8 | Verification under a storm is ten times slower (three evals: 51 minutes). | Sessions burn hours | Run evals in calm windows, or on `kaby` once it exists. |
| 9 | A negative-test leg that was never run shipped in a worktree. | It would have failed the first real run | Run a new leg the moment it is written. |
| 10 | Deploy attempts are scattered across watchers of several sessions; the 06:21 one died mid-battery and nobody owns the outcome. | A battery of 20 to 35 minutes of IO for nothing | One armed watcher at a time, named after its payload, with its log path written into the report that armed it. |

## f) Things to do next

Impact: C critical, H high, M medium, L low. Effort: S under 30 min, M 30 min to 2 h, L over 2 h. "Where" says where the item is filed; "library only" means a domain library row and no queue row, because it waits on a deploy or on the owner.

| # | Task | Impact | Effort | Category | Where |
| --- | --- | --- | --- | --- | --- |
| 1 | Deploy the tree (caption server removed, sweep off socket ports) in a calm window and run the post-deploy checks of `docs/todo/services.md:230` leg 5. | C | M | Bug | `docs/todo/services.md:230`, `docs/todo/ai-stack.md:216`, `220` (library only, deploy wait) |
| 2 | Decide the pool's concurrency while the desktop is in use, or accept the storms. | C | S | Decision | `docs/todo/stability.md:20` (data point added) |
| 3 | Decide vision on the chat brain: mount the projector, soak once, or keep e4b. | H | M | Decision | `docs/todo/ai-stack.md:35` (note added) |
| 4 | After the deploy: re-point `~/.config/visionreviewd/websites.json` and read `/v1/models` on 8127. | H | S | Bug | `docs/todo/ai-stack.md:222` (new, library only) |
| 5 | After the deploy: one real review through visionreviewd with e4b, review file read back. | H | M | Quality | `docs/todo/ai-stack.md:216` |
| 6 | Fix the guard's driver bar so a unit is measured against the movers, not against its parent slice. | H | M | Bug | `docs/todo/stability.md:567` (existing) |
| 7 | Make `nix-import-lint` green again (the absent rpi3 netbird secret). | H | S | Quality | `docs/todo/pipeline.md:1339` (existing, queued) |
| 8 | Build `checks.x86_64-linux.features-drift` and `.doc-counts` against the new `FEATURES.md` row and `CHANGELOG.md` entry. | M | S | Quality | not harvested: part of item 1's deploy battery; nothing to file |
| 9 | Run `nix flake check --no-build --all-systems` once over the change. | M | L | Quality | not harvested: part of item 1 |
| 10 | Decide whether a quiet mode belongs in the repo; if yes, write it with a selftest. | H | M | Feature | not harvested: owner decision, question 1 |
| 11 | Write down in AGENTS.md that IO priority does not throttle on this box and that scripts under `systemd-run` must export PATH (the second is documented only in the APFS section). | M | S | Documentation | not harvested: two sentences; done when the owner agrees on wording |
| 12 | Render the user-level `fleet-review` config from home manager so it cannot drift from the system alias. | M | M | Quality | not harvested: follows from item 3 |
| 13 | Trash the caption weights (9.9 GB) once no kept generation names them. | L | S | Cleanup | `docs/todo/ai-stack.md:221` (new, library only) |
| 14 | Re-point the `~/.cache/vision-fix/wt2` draft away from `:8128` before anyone ports it. | M | S | Bug | `docs/todo/ai-stack.md:220` (note added) |
| 15 | Give visionreviewd a way to see its screenshots (`BindReadOnlyPaths` or a user unit); it has found nothing to review since 2026-12-03. | M | M | Feature | existing rows of the 2026-12-11 reports; not filed again |
| 16 | `hermes-perms-heal`: stop walking all of `/home/hermes` on every hermes restart. | M | M | Bug | `docs/todo/services.md:800` (existing) |
| 17 | Find what cut off the deploy attempt of 06:21 and whether its watcher is still armed. | M | S | Bug | not harvested: I do not know whose it is |
| 18 | Add a lint for todo rows and runbooks that name units the tree no longer defines. | M | M | Quality | not harvested: idea from this session, ROADMAP fuel |
| 19 | Record per-device disk utilisation in `scripts/session-start-probe.sh`, so a storm reading names the device. | M | S | Feature | not harvested: idea, ROADMAP fuel |
| 20 | Check the upstream `vision-review-agent` activation template (`docs/activation/visionreviewd-websites-17.json`) for the stale `:8128`. | L | S | Documentation | not harvested: other repo, not read |
| 21 | The old sweep's daily run: confirm on the next boot that no `llama-vlm-*@` instance exists in the journal after the sweep's run 15 minutes in. | H | S | Bug | `docs/todo/services.md:230` leg 5 |
| 22 | `llama-vlm-e4b` through its public socket has never answered a real vision request on the iGPU build outside a sandbox. | M | M | Quality | `docs/todo/ai-stack.md:48`, `216` |
| 23 | Re-rank the NOW block; it was not re-read after the 2026-12-12 block. | L | S | Cleanup | `TODO_LIST.md` NOW block |
| 24 | The restore drill I stopped (`forgejo-restore-drill`) did not finish this week. | L | S | Bug | nothing filed: its timer runs it next Sunday; check its last result then |
| 25 | Remove the four ad-hoc scripts under `~/.cache/io-now/` once a real quiet mode exists, or keep them as its seed. | L | S | Cleanup | nothing filed |

Harvest: no queue row was minted and none closed. Library only: two new rows in `docs/todo/ai-stack.md` (221, 222) and three dated notes on existing rows (`ai-stack.md` 35 and 220, `stability.md` 20). Items 8, 9, 11, 17 to 20, 23 to 25 are deliberately not harvested: 8 and 9 belong to the deploy of item 1, 11 needs the owner's wording, 17 is another session's, 18 and 19 are ideas for `ROADMAP.md`, 20 is another repository, 23 is housekeeping for the next session start, 24 has a timer, 25 waits on item 10.

## g) Questions

1. **The pool against the desktop.** When you are at the machine, should the agent pool be capped or paused by default, and at how many concurrent agents? I measured 60 agent processes with 28 linters on one box and can cap it in `tq-agent-pool`; I cannot decide how much fleet throughput you want to give up for a quiet desktop.
2. **Vision.** Do you want vision on the chat brain (I mount the projector, run one 43.65 GB soak with an image, and delete e4b if it answers), or keep e4b as the reviewer until a measured comparison exists? The options matrix of 2026-12-11 lists both; neither has been run with an image on this box.
3. **The deploy.** When may I run the deploy that makes this live? It restarts llama-vlm, visionreviewd and the sweep timer, plus everything master has collected since generation 1046, and it needs a calm window that the pool is denying right now.

## Later reading (2026-12-13 11:21 CET)

Written by the continuation of the session, after the order to wait. Every command was read-only. It corrects two rows of this report: section d row 4 ("the storm is back") was false for about half an hour and is true again, and the order line's "fully reverted" holds for priorities only.

| Fact | Command or artifact | Reading |
| --- | --- | --- |
| Landed | `git log --oneline`, `git show --stat` | the report, the `docs/status/README.md` addendum and the harvest notes are carried by the daemon's commits `3e544bf87` (10:36), `0a66f1e9f` (10:40) and `6b864d34d` (10:42); tree clean at 10:46; HEAD `dd57d0b69` at 11:25 with four foreign commits on top |
| Doc gates on the final tree | `scripts/check-todo-system.sh`, `scripts/check-doc-links.sh`, about 10:50 | both rc 0; 159 older reports are unharvested, this one is not among them |
| Running system | `readlink /run/current-system`, `/nix/var/nix/profiles/system`, `pgrep -f 'bin/deploy\|nh os\|switch-to-configuration'`, `/etc/visionreviewd/config.json` | unchanged: `gwmrnh4fgqqsmk4rpb99bslniwxg6z16`, `system-1046-link`, no deploy or switch process; the live daemon still names `nsfwcaption-qwen3-vl-8b-v3` on `http://127.0.0.1:8128/v1` |
| Pressure | `/proc/pressure/io`, `/proc/loadavg` | avg10 2.5 % and avg60 5.1 % at about 10:50; 3.1 % and 7.2 % at 11:04 with 40 agent processes asleep and no `golangci-lint`, linker or nix process; avg10 39.4 %, avg60 40.5 % and load 30.7 at 11:21 |
| Processes of my pause | `/proc/*/stat` state `T`, cross-checked line by line against `~/.cache/io-now/relief-20261213-062815.log.stop` (98 lines) | 26 of the 98 are stopped again at 11:21, all `crush`; two children of them are stopped with them (a `ps` started 10:20:13 and a `golangci-lint-l` process started 10:08:32, so their groups ran after the resume of 09:55); 31 are alive and running, among them the auto-commit daemon's process and the pool client; 41 are gone; none is in the idle disk class |
| Why a resume could not hold | `ps -o pid=,pgid=,tpgid=,lstart=`, `readlink /proc/<pid>/fd/0` | every stopped session is its own process group and is not the foreground group of its terminal; in 25 of the 26 the foreground job is a newer `crush` started between 08:56 and 09:07, while the old one was still stopped; in one (`pts/17`) it is `fish` at its prompt; two checked sessions have that terminal as stdin |
| The deploy attempt of 06:21 | `stat` of `/var/log/systemnix-deploys/2026-12-13_06-21-15.log` | last written 06:25:30, 2 min 45 s before my first relief action (06:28:15): my pause did not cut it. What did is still unknown (section f item 17) |
| Session-start probe | `scripts/session-start-probe.sh`, run 10:58 (missed earlier, section "Short answers") | 3 of 8 workflows green (dns-blocklist-drift, nixpkgs-compat, hermes-bump); 3590 open queue rows (2460 ready, +5 in 7 days); pool budget 4 of 30 spent; 51 pool tasks in 7 days (40 cancelled, 4 completed, 2 dead, 4 pending, 1 running); 7 failed units, among them `forgejo-restore-drill` (Result=signal, status 15: the drill I stopped at 06:29) |

**Inference, not verified:** the second stop is the terminal's job control. A stopped job that receives `kill -CONT` from outside comes back behind whatever owns the terminal now; a background job that reads its terminal gets SIGTTIN, and its whole process group stops. That fits the group-wide stops (parent and child) and the staggered times (10:20 to 11:11). I found no script, timer or unit that sends SIGSTOP: no transient unit, no timer named relief or quiet on the system or user manager, nothing in the pool's journal since 10:15, three commands in the sudo journal between 10:15 and 10:50 (the last is `btop` at 10:45:54). The kernel keeps no record of the signal, so the cause is the best explanation, not a measurement.

**Consequences.** The 26 stopped sessions are the owner's own `crush -y` jobs, one per terminal, each behind a newer session of the same terminal. I did not resume them and will not without the word: a resume restarts their agent work behind the newer sessions (that is what the 10:13 storm was made of) and they stop again at their next read. Left stopped they cost memory and whatever locks and worktrees they hold. Nothing else of the relief is left behind: no timer, no transient unit, no priority change.

**Corrected at 14:10 (the 14:07 report):** the paragraph above said the 10:13 storm was "made of" the resumed sessions. I never attributed those bytes to a session. Both the old and the newer sessions were running at 10:13, and the pressure read avg10 39 % at 11:21 and 62 % at 11:29 with these sessions stopped, so a storm does not need them. The row above that says "none is in the idle disk class" was, at 11:21, backed by a check of the 28 stopped processes only; at 14:10 all 57 living members of the stop list read best-effort, and the 56 of them that the priority log lists hold their logged nice value. Count at 14:10: 27 stopped (one more than at 11:21), together 0.2 GB resident and 2.9 GB swapped.

Harvest: nothing harvested and no row closed by this section; one question added (4).

4. **The 26 stopped sessions.** Leave them stopped, or end them? They are your own `crush -y` jobs behind newer sessions of the same terminals. Ending them loses whatever they had in flight; leaving them costs memory. I will not resume them.
