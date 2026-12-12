# Qwen4 brain swap for llama-chat: in tree, soaked three times, negative legs 13 of 13 green, NOT deployed (guard gate shut); production llama-chat down since 21:32 — full status and self-review

_2026-12-11 22:35 CET, evo-x2. One task: make `Qwen4-35B-A3B-Uncensored-AD-Q5_K_M` the default brain of `services.llama-chat`,
in Nix, verified, deployed, verified live. Written on owner order; a point-in-time snapshot (later state is appended at the end, never rewritten)._

## Scope line

**Verified in the resumed context (fresh commands, 22:06 to 22:33):**

| Fact | Command or artifact | Reading |
| --- | --- | --- |
| HEAD | `git rev-parse --short HEAD` | `c843f518d` at 22:06:11, `4fa148de5` at 22:12:54, `3f5e220c2` at 22:33:01 (three moves in 27 minutes, other sessions committing) |
| Swap intact at HEAD | `git show HEAD:modules/nixos/services/llama-chat.nix` at `4fa148de5` | `loadMode` default `"mmap"` (:534), `modelPath` default the Qwen4 shard 1 (:557), `alias` default `"qwen4-35b-a3b-uncensored"` (:563), `memoryMax` default `"64G"` (:627); working copy identical to HEAD for the five swap files (`git diff --quiet HEAD`) |
| Module changes since the proven rev | `git diff af2e39f34..HEAD -- modules/nixos/services/llama-chat.nix` | comments and one option description only; `flake.lock` moved one small input (revCount 607 to 608), not nixpkgs |
| Negative legs | job 0BB, `~/.cache/qwen4-trial/nix/neg-lints-llamachat2.log` | `13 passed, 0 failed`, rc 0, 59 min 26 s (4 eval legs, 9 build legs of the `llamachat` group) |
| Swap commits | `git log -S'Qwen4-35B-A3B-Uncensored' -- modules/nixos/services/llama-chat.nix` | first commit naming the shard: `5250b9c7d` (20:46); the module was touched by 5 commits today (`5250b9c7d`, `27131c397`, `43715f5be`, `232cfc77e`, `64b54e20f`); 20 commits touch the swap's five files since; all heuristic daemon commits that carry other sessions' files too |
| Running generation | `readlink /run/current-system`, `ls /nix/var/nix/profiles/` | `brsqjbad8016a1jpyfwvnvwpkgfhr3zl-nixos-system-evo-x2-27.05.20261206.f13cc22`, profile `system-1044-link` (21:00), newest deploy log `2026-12-11_20-22-31.log`; the socket unit's description still names `qwen3.6-35b-a3b-aggressive` |
| Production llama-chat | `busctl get-property … llama_2dchat_2esocket … ActiveState`, `ss -ltnH 'sport = :8850'` | socket `inactive`, 0 listeners on 8850 at 22:06:56, 22:08:27 |
| Socket timeline | `journalctl -u llama-chat.socket --since '2026-12-11 21:25:00'` | closed 21:32:25; then cycling: listening 21:48:07, 21:51:22, 21:52:47, 21:53:28, 21:55:00, 22:04:17 and closed again each time (last close 22:06:13) |
| Who cycles it | `journalctl _COMM=sudo --since 21:25` | 82 `slot_soak.sh` runs under `~/.cache/bl-llama/` (77 naming `qwen4-35b-a3b-uncensored`, 4 `small`, 1 `bonsai-2.5-27b-q2_0`); each of the 6 later runs starts within 1 s of a socket close (21:48:26, 21:51:33, 21:53:02, 21:53:38, 21:55:19, 22:06:13); transient unit `llama-chat-slot-soak.service` (`/run/systemd/transient/`) started 22:06:33, active at 22:08; 0 sudo lines since 21:31 name my `qwen4-trial` directory |
| Box at 22:06 | `/proc/loadavg`, `/proc/pressure/io`, `/proc/meminfo`, guard journal | load 61.9 / 126.2 / 147.7; io PSI some avg10 13.3 %, avg60 37.4 %, avg300 48.5 %; MemAvailable 43.9 GB; SwapFree 1.4 GB of 65.0 GB; 9 IO-PAUSE trips in the hour (last: #15900 at 22:05:34) |
| Trial boundaries | `grep` over `~/.cache/qwen4-trial/run{1,2,3,3b}.log` | production socket stopped 19:27:30, 20:56:22, 21:19:48, 21:24:18; each log ends with a restore line (`llama-chat.socket=active listeners_8850=1`) at 20:10:33, 21:19:11, 21:23:57, 21:30:23 |

**Verified earlier in this session (artifacts on disk under `~/.cache/qwen4-trial/`, read then; the arm boundaries and probe lines were re-read now):**
render check build rc 0 (`nix/build-test6.log`); evo-x2 toplevel eval rc 0 in a frozen worktree at `af2e39f34` (`nix/toplevel-eval.log`, 17 min); the four trial logs and their journals (`run2/journal-qwen4-131k.log`, 13,301 lines; `run3b/journal-hipblaslt.log`); formatter 0 changed; TODO gate rc 0.

**NOT verified (and why):**
- The swap in the running system: NOT deployed. Generation 1044 still names Qwen3.6.
- Live behaviour of the new brain under the real unit: catalogue, first real load, one real turn, the consumers (`inboxclean`, crush through ai-meter). Not started, nothing is deployed.
- A toplevel eval at HEAD: the proof covers `af2e39f34`. Since then: comments, one option description, the negative-test script and other sessions' files (home-assistant, broadwell, kaby tests).
- The size of the mmap versus none difference: trial 1's `none` arm ran inside an IO storm (load 194 to 313), so "5x slower" is confounded; only the resident-table difference is structural.
- Any effect of `ROCBLAS_USE_HIPBLASLT=1`: trial 3b overlapped another session's Qwen4 soak (its first run is 14 s before my arm), so its 202 s cold start measures a loaded box.
- `--lazy-mode on` in the router's child on llama.cpp 1.1.1: only `--load-mode` was read from a child's journal, on 1.1.0.
- Vision (mmproj) behaviour of the Qwen4 shards; sha256 of the shards; whether llama-chat has a Gatus check (the runbook says no, library row 27 says yes).
- Generation 1044's profile anchor and boot entry (other addenda say "not anchored"; not probed here).
- The memory number of a calm cold start: every cold start measured today ran on a loaded box.

## a) FULLY DONE

In tree, committed (by the auto-commit daemon), green at HEAD `3f5e220c2`. Nothing in this section is live.

| # | What | Evidence | Files |
| --- | --- | --- | --- |
| a1 | The default brain moved to Qwen4 shard 1 in the module defaults: `modelPath`, `alias` = `qwen4-35b-a3b-uncensored`, `memoryMax` = `64G`, and a new `loadMode` option (`none` or `mmap`, default `mmap`, `mmap` adds `--lazy-mode on`) instead of riding on llama.cpp's `auto` resolution | defaults read at HEAD (scope line); evo-x2 toplevel eval rc 0 at `af2e39f34` | `modules/nixos/services/llama-chat.nix` (:235-236, :529-534, :555-563, :625-627); comments in `platforms/nixos/system/configuration.nix` |
| a2 | Render check pins the brain: the preset INI's primary id and path must equal the module's alias and shard 1, and three new pins stop silent fallbacks (the fallback model ids of paperless-gpt and paperless-triage, the fallback path of `bench-cold-load.sh`) | `nix build .#checks.x86_64-linux.llama-chat-accelerator` rc 0 (`nix/build-test6.log`) | `tests/test-llama-chat-accelerator.nix` (`presetCheck`, :273-304) |
| a3 | Permanent negative legs: 9 build legs added to the `llamachat` group (stale preset id, shard 2 as primary, context below the gate, `loadMode` default `none`, `--lazy-mode` made unconditional, `memoryMax` 48G, both paperless fallbacks stale, bench fallback stale, plus a comment-only control) | `13 passed, 0 failed`, rc 0, job 0BB | `scripts/negative-test-lints.sh` (:1659-1675) |
| a4 | Sandbox soak, trial 1 (mmap versus none, 8192 ctx): both arms harness rc 0; chat, tool call, logprob ranking, thinking all answered | `run1.log`: mmap health 141 s, none 713 s (storm-confounded) | `~/.cache/qwen4-trial/trial.sh`, `run1/` |
| a5 | Sandbox soak, trial 2 (pinned context 131072, q8_0 KV): harness rc 0; health 111 s; probes 22 to 31 tok/s; long prompts of 13,442, 63,070 and 119,211 tokens prefilled at 906, 658 and 483 tok/s, all `finish=stop`; second arm (bonsai at 32k) harness rc 0 | `run2.log`, `run2/probes-qwen4-131k.log`, `run2/p6b-*.log`, `run2/journal-qwen4-131k.log` | `trial2.sh`, `p6b.sh` |
| a6 | Sandbox soak, trial 3b (the production unit's `ROCBLAS_USE_HIPBLASLT=1` and `--threads 12`): harness rc 0; probes answered; 12,829-token prefill at 566 tok/s | `run3b.log`, `run3b/probes-hipblaslt.log`, env line `HSA_ENABLE_SDMA=0 ROCBLAS_USE_HIPBLASLT=1 HSA_OVERRIDE_GFX_VERSION=11.5.1` | `trial3.sh`, `hipblaslt-server.sh` |
| a7 | evo-x2 toplevel evaluation proven in a frozen worktree | rc 0 at `af2e39f34`, `nix/toplevel-eval.log` | worktree `~/.cache/qwen4-trial/wt` |
| a8 | Docs: runbook (three trials, long-prompt table, swap checklist, wrapper note), CHANGELOG entry, FEATURES row, AGENTS.md GPU note, storage guide note, `ctxSize` description (measured 1360 MiB KV at 131072), module comments, rollback wording corrected in five places (there is no single swap commit) | `nix fmt` 0 changed; TODO gate rc 0 | `docs/services/llama-chat.md`, `CHANGELOG.md`, `FEATURES.md`, `AGENTS.md`, `docs/agents/storage.md` |
| a9 | Todo rows: premise note on the bench row, update note on the bench row, a `[watch]` row (`thinkingDefault` must move to `--reasoning off`), a `[blocked:deploy]` row with a 5-step verification recipe | TODO gate rc 0 | `TODO_LIST.md:145`, `docs/todo/ai-stack.md:32-34` |
| a10 | Tools written: argv-safe long-prompt probe (body from a file), live-verification script with steps (state, unit, listener, load, warm, after; read-only steps dry-run), deploy watcher (armed 21:41:55, disarmed 22:03:30, never fired) | files in `~/.cache/qwen4-trial/` | `p6b.sh`, `verify-live.sh`, `deploy-when-allowed.sh` |

Measured on Qwen4 (HIP 1.1.1, unit-shaped sandbox; all under load, none on a calm box):

| Trial | Cold start to health | Memory cost (MemAvailable lost + zram) | Cgroup peak | Probes |
| --- | --- | --- | --- | --- |
| 1 mmap+lazy, 8192 ctx | 141 s | 16.1 GB + 9.0 GB | 28.4 GB | chat 29 tok/s, tool 33 tok/s, YES -0.01 / NO -6.72, thinking on 391 |
| 1 none, 8192 ctx, inside an IO storm | 713 s | 25.1 GB + 7.1 GB (VmRSS 16.66 GB) | 23.2 GB | chat 29 tok/s, tool 33 tok/s, YES -0.01 / NO -6.72 |
| 2 mmap+lazy, 131072 ctx | 111 s | 18.0 GB + 14.9 GB | 28.4 GB | 22 to 31 tok/s; 13k / 63k / 119k tokens at 906 / 658 / 483 tok/s prefill, 29 / 21 / 21 tok/s generation |
| 3b mmap+lazy, 131072 ctx, hipBLASLt, beside another session's Qwen4 soak | 202 s | not isolated | 28.8 GB | first chat 8 tok/s (cold), tool 28 tok/s, YES -0.01 / NO -7.66, 12.8k tokens at 566 tok/s |

## b) PARTIALLY DONE

| # | What works now | What is open | Blocker | Effort |
| --- | --- | --- | --- | --- |
| b1 | The swap is complete in tree and proven by eval, render check, 13 negative legs and three soaks | It is not deployed: generation 1044 still serves Qwen3.6 | deploy.sh's entry gate: 60 minutes without a guard trip, io PSI avg10 under 20 %, MemAvailable at least 10 %; 9 trips in the hour before 22:06, other sessions' soaks and builds keep the box loaded. Not forced (the override is the owner's token, question g2) | S once a window opens; the build length is unknown (53 commits since the proven rev, other sessions' changes ride along) |
| b2 | Live verification script exists, its read-only steps ran against the current system | The real run: unit file names Qwen4, catalogue lists the new id as primary, first real load, one real turn, one tool call, `inboxclean doctor`, one crush turn through ai-meter | needs b1 | M |
| b3 | Production llama-chat was restored after each of my four trial windows (restore lines in the scope table) | Production is down again since 21:32:25 and cycles with another session's soak (6 cycles since 21:48) | not mine to restart: the other session's script restores the socket at the end of each run, and a request now would load the old 23.4 GB brain beside its soak on a box with 1.4 GB of swap left (question g1) | S |
| b4 | The report (this file) | README addendum, the decision row, formatter run, TODO gate | next steps, minutes | S |
| b5 | Negative legs green (13 of 13) | they ran on the shared tree while other sessions committed; the group is not part of a green CI (`negative-tests.yml` is red on auth, see AGENTS.md) | none | done |
| b6 | Toplevel proof at `af2e39f34` | a proof at the rev that will actually deploy | the deploy's own build is the proof; a separate pre-eval costs 1 to 17 min on this box | S |
| b7 | Docs say "in tree, deploy pending" in six places | flip to "deployed, generation N" after b1 and b2 | needs b1 | S |
| b8 | Watcher for the pressure gate written and tested in probe mode | a deploy loop that also waits for a clean and cold tree (the `deploy-when-quiescent.sh` gates) and re-arms after a refusal | next step | S |

## c) NOT STARTED

| # | What | Why not | Priority |
| --- | --- | --- | --- |
| c1 | Deploy and live verification | owner said wait at 22:03; the gate is shut anyway | Critical, first |
| c2 | Pre-warm after boot and after each unit start: a cold start of 111 to 202 s (713 s in a storm) against consumers' timeouts (ai-meter's wait budget is 270 s) | design decision (warm unit, `ExecStartPost`, or longer idle TTL) | High |
| c3 | Audit of the consumers' HTTP timeouts against the measured cold start (inboxclean, paperless-gpt, paperless-triage, crush) | needs the deployed unit to measure for real | High |
| c4 | `thinkingDefault` from `--chat-template-kwargs {"enable_thinking":…}` to `--reasoning off` / `--reasoning on` (llama-server 1.1.1 deprecates the old switch; library row 33) | out of the swap's scope | High, small |
| c5 | Router child on 1.1.1: read `--lazy-mode on` from a live child journal | needs the deployed unit | High, small |
| c6 | Vision: wire or drop the mmproj file next to the shards | product decision (question g3) | Medium |
| c7 | sha256 of both shards recorded in the runbook; an integrity check at eval or build time | not done | Medium |
| c8 | Calm-box A/B: mmap+lazy versus none; hipBLASLt on versus off | no calm window all day | Medium |
| c9 | Remove the dead `or "…"` fallback literals in paperless-gpt and paperless-triage (I pinned them instead) | decision (library row, this report) | Medium |
| c10 | `bench-cold-load.sh` measures with the unit's posture (today it passes `--load-mode none` and no lazy flag) | noticed, not changed | Medium |
| c11 | A soak lock for production llama-chat: one flock file every harness takes before it stops the socket | noticed today, twice (my trials, another session's soak) | High, small |
| c12 | Gatus check and freshness for llama-chat (catalogue answers within N seconds); reconcile the runbook ("no gatus check") with library row 27 | unverified which is true | Medium |
| c13 | Decision row for the trial quants (IQ2_XS 23 G, IQ3_S 29 G), the old Qwen3.6 file (23.4 GB), hot tier for shard 2, cold-start strategy, guard IO-PAUSE pattern | this report writes it | Medium |
| c14 | Cleanup: worktree `~/.cache/qwen4-trial/wt`, 153 MB of trial artifacts; move `p6b.sh` and `verify-live.sh` into `scripts/` or drop them | after the deploy | Low |
| c15 | Answer quality beyond the probes (one-word answers, one tool call, one logprob ranking, long-prompt summaries): a small real-task check through inboxclean | needs the deployed unit | Medium |


