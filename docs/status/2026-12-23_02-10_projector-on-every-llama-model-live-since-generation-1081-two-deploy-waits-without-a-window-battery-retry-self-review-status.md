# Projector on every llama.cpp model: live since generation 1081, self-review, status

_Scope of this report:_ the session of 2026-12-21 to 2026-12-23 that implemented the owner's
directive "`--mmproj` is always added for all llama models that support it", and what that
session saw on the box while doing it. It describes `232d2307c` (`git rev-parse --short HEAD`
at 02:10 on 2026-12-23). Nothing outside this work was researched.

**Verified for this report (commands run at the times named):**

- `/etc/systemd/system/llama-chat.service` read at 01:07 and 02:10: `ExecStartPre` runs
  `llama-mmproj-preset-llama-chat /run/llama-chat/models.ini`, `ExecStart` runs
  `llama-server --models-preset /run/llama-chat/models.ini`. The file was written at 01:00:01.
- `/run/llama-chat/models.ini` (545 bytes, written 22:18 on 2026-12-22) read at 23:10: line 20
  `mmproj = /data/models/llm/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M/mmproj-Qwen4-35B-A3B-F16.gguf`
  under `[qwen4-35b-a3b-uncensored]`; the bonsai section has no such line.
- The argv of the live processes (`pgrep -af` through `scripts/redact-argv.sh`) at 01:07 and at
  02:10: the router's child (pid 190977 at 02:10) runs `--model /data/models/llm/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M-00001-of-00002.gguf`
  followed by `--mmproj /data/models/llm/Qwen4-35B-A3B-Uncensored-AD-Q5_K_M/mmproj-Qwen4-35B-A3B-F16.gguf`.
- The journal of `llama-chat` since 22:15 on 2026-12-22: one start (22:18:04 to 22:18:12,
  pid 1445039, still the router at 02:10) and at 23:27:35 the router's own `load:` lines
  naming that `--mmproj` file.
- `/v1/models` over `/dev/tcp`, HTTP 200: on 127.0.0.1:8851 and 127.0.0.1:8850 at 23:10 and at
  01:07; on 8850 at 02:12 (`qwen4-35b-a3b-uncensored ["text","image"]`, `bonsai-2.5-27b-q2_0 ["text"]`).
- `/etc/systemd/system/llama-vlm-e4b.service` read at 01:07: `ExecStart` runs
  `llama-mmproj-exec auto <model.gguf> <mmproj.gguf> -- llama-server -m ...`.
- The two deploy logs `/var/log/systemnix-deploys/2026-12-22_21-56-43.log` and
  `2026-12-23_01-03-49.log`, read at 23:06 and at 02:12; the list of `deploy exited` lines of
  2026-12-22; `git worktree list` and `git status --short` at 01:55 (clean, no worktree of this
  session left).
- Selftest `bash scripts/test-llama-chat-catalogue.sh`: 50 passed, 0 failed at about 01:45;
  on a copy without the retry 49 passed, 1 failed (the new leg).
  `nix build --no-link --print-out-paths .#checks.x86_64-linux.llama-chat-catalogue-selftest`
  from a clean worktree at `cc24f472f` with the final script copied in: rc 0.
  `bash scripts/check-todo-system.sh` rc 0 and `bash scripts/check-doc-links.sh` "OK" at
  about 01:20 (before the report and the todo edit of this report were written).

**NOT verified here:**

- No image was ever sent to the brain. Every proof stops at "the projector is mounted": the
  argv, the journal, the listing. That the model sees an image is not shown.
- Whether crush can send an image through its `llama-chat/...` model entries was not read.
- kaby: the wiring is render-tested only. Whether `kaby.ai.enable` is on for the real host was
  not established (a grep over `systems/kaby*.nix` printed nothing; the option lines in
  `platforms/nixos/kaby/default.nix` were not attributed).
- The hollow-leg window of section d2 was read from the commits at 02:24 (`git show` of
  `02c1b28d2`, `711cd4523`, `db367eeb8`, grepped for the reset line): the first carries the
  new leg without the reset, the second the reset before the assignment it depends on, the
  third the final script.
- Whether the negative groups `llamammproj` and `llamammprojhost` select their control legs
  under the `CASES=` filter was not re-read. Their 16 legs passed on base `41e58da2c`.
- The "about half of the polled minutes" figure in section d1 is counted by eye from the poll
  lines of the session transcript (the waiter printed to the tool output, not to a file).
- The cause of each foreign failure in section d is not investigated; they are listed as seen.

## What was forgotten, what could have been better, what to improve

**Forgotten or left open**

1. The vision path is proven to the projector, not to a picture. No image request was sent:
   the rule needs about 45 GiB spare and the box had 18 to 26 GiB all afternoon and evening.
   At 02:10 `MemAvailable` read 63.3 GiB and the brain was loaded by a real request, so the
   test is possible now.
2. The crush side. The owner uses the brain through crush. If crush's model entries for the
   brain declare no image input, the projector is mounted and crush still cannot send a picture.
   That was not checked.
3. My own deploy never happened. The change went live through another session's forced deploy.
4. A new selftest leg passed for the wrong reason for six minutes (01:38 to 01:44) and the
   script was red for five more (01:44 to 01:49), while the auto-commit daemon committed each
   intermediate state of it. The mutation proof caught it; the last commit carries the fix.
5. `kaby.ai.enable` on the real host was not read, so the reach of the broken `pathExists`
   assertion (section d6) is unknown.

**Could have been done better**

1. Two blocking waits of 80 and 66 minutes kept the session alive for 146 minutes without a
   window; the owner interrupted the session twice for its length. One bounded wait, then the
   close-out "in tree, live from the next deploy" would have cost 30 minutes and lost nothing,
   because another session's deploy carried the change anyway.
2. The first wait loop failed in one line: the agent tool shell has no `SECONDS`. A script under
   real bash was the right shape from the start.
3. The test script for the retry was edited in the main tree, leg by leg. A leg and the mutant
   that must fail it belong in one batch, developed in a worktree and ported whole.
4. The vision check was a false green under `--impure` for a whole stretch until the pure form
   showed it red (fixed in `f2e8d02d5`).
5. The smoke failure on my own unit in the generation 1081 battery was read to its cause only
   after the deploy was long over. Reading the battery's FAIL lines on my units first, before
   the status phrases, would have been the right order.

**Can still be improved**: everything in sections e and f.

## a) FULLY DONE

| #  | What                                                                                                                                                                                                                                                                                                                                                      | Evidence                                                                                                                         |
| -- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| 1  | One shared rule that mounts a model's projector at the unit's start: `lib/llama-mmproj.nix` (`llamaMmproj`: `assertions`, `bin`, `execStart`, `line`, `option`, `presetStart`, `type`), its shell library `libexec/llama-mmproj.sh` (`mmproj_find`, `mmproj_resolve`, `mmproj_preset_add`) and `bin/llama-mmproj-exec`                                    | `6fb2094c2` (2026-12-22 16:55, 41 files, 1471 insertions, 97 deletions), `f2e8d02d5` (17:26, 8 files)                            |
| 2  | The chat brain: option `services.llama-chat.mmproj` (true for the primary model, null per catalogue model), an `ExecStartPre` that writes the projector lines into `/run/llama-chat/models.ini`, the router started on that file, eval assertions against a hand-set projector flag or key                                                                | Live: unit file read at 02:10; `models.ini` line 20; child argv; listing `["text","image"]`                                      |
| 3  | The vision server: shared `mmproj` option (default true), `mmprojOf`, `ExecStart` through `llama-mmproj-exec`, `mmprojPath` kept as an alias                                                                                                                                                                                                              | `f2e8d02d5`; unit file read at 01:07                                                                                             |
| 4  | kaby: `kaby.ai.mmproj`, `ExecStart` through `llamaMmproj.execStart`; `tests/test-kaby-config.nix` gained 4 cases                                                                                                                                                                                                                                          | `f2e8d02d5`; check `kaby-config` green in pure evaluation (not deployed to the host)                                             |
| 5  | Battery: a projector leg in `scripts/lib/llama-chat-catalogue.sh` (a model listed text-only beside a projector fails the battery)                                                                                                                                                                                                                         | PASSED live in the generation 1082 battery, log line 661: "1 listed with images, none text-only"                                 |
| 6  | Script selftest `scripts/test-llama-chat-catalogue.sh`                                                                                                                                                                                                                                                                                                    | 50 passed, 0 failed (about 01:45); flake check `llama-chat-catalogue-selftest` rc 0 in pure evaluation from worktree `cc24f472f` |
| 7  | Negative-test legs: group `llamammproj` (14) and `llamammprojhost` (2) in `scripts/negative-test-lints.sh`                                                                                                                                                                                                                                                | "16 passed, 0 failed" on base `41e58da2c` (`~/.cache/llama-mmproj/neg/wt5-verify.log`)                                           |
| 8  | Render and behaviour test `tests/test-llama-mmproj.nix` with fixtures under `tests/fixtures/llama-mmproj/`                                                                                                                                                                                                                                                | check `llama-mmproj` green in pure evaluation from the main tree                                                                 |
| 9  | evo-x2 toplevel evaluation with the change                                                                                                                                                                                                                                                                                                                | rc 0 from clean worktrees at `41e58da2c` and `f2e8d02d5`                                                                         |
| 10 | Documentation: runbook section in `docs/services/llama-chat.md`, the projector paragraph in `docs/services/llama-rag.md`, the kaby note in `docs/services/kaby.md`, rows in `docs/DOMAIN_LANGUAGE.md`, the decision sub-item in `docs/todo/ai-stack.md`, the `CHANGELOG.md` entry, the lesson in `AGENTS.md`, two `FEATURES.md` rows, the fixtures README | in the two commits above                                                                                                         |
| 11 | Status phrases in `CHANGELOG.md`, `FEATURES.md` (2 rows), `docs/services/llama-rag.md`, `docs/todo/ai-stack.md` now read "live since generation 1081"                                                                                                                                                                                                     | `git grep` on HEAD at 01:55: 4, 3, 1, 1 hits; daemon commits between 01:10 and 01:25 (hashes not captured)                       |
| 12 | The battery's listing check makes one slow retry (20 s pause, 60 s probe) before it fails a router that answers nothing                                                                                                                                                                                                                                   | `e1b6be7c2` (lib), `db367eeb8` (selftest, 01:49); mutant without the retry fails the new leg 49 of 50                            |
| 13 | Cleanup: every scratch worktree of this session trashed and pruned; evidence kept under `~/.cache/llama-mmproj/`                                                                                                                                                                                                                                          | `git worktree list` at 01:55 shows none under `llama-mmproj`                                                                     |

## b) PARTIALLY DONE

| # | What works                                                                                                                        | What is open                                                                                                                        | Blocker                                                | Effort |
| - | --------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------ | ------ |
| 1 | The projector is mounted on the live brain and the vision server                                                                  | An image request answered by the brain, and one through crush                                                                       | none now: 63.3 GiB spare and the brain loaded at 02:10 | S      |
| 2 | The listing names the brain `["text","image"]`                                                                                    | The crush model entries' image capability, and the `crushLensCheck` pin for it                                                      | not read yet                                           | M      |
| 3 | kaby's wiring renders and its check is green                                                                                      | Deploy to the host, first boot on the hardware, the live `ExecStart`                                                                | the host's first boot; `kaby.ai.enable` state unknown  | M      |
| 4 | Preset models get their projector line at start                                                                                   | A model added through `services.llama-chat.router.models` (no preset section of its own)                                            | not proven either way                                  | S      |
| 5 | Two of the three llama.cpp units on evo-x2 go through the rule (`llama-chat`, `llama-vlm-e4b`), and so does kaby's server in tree | `llama-embeddings.service` runs `llama-server` outside the rule (an embedding model, no projector expected) and nothing audits that | none                                                   | S      |

## c) NOT STARTED

1. An image request end to end (the owner's actual goal: pictures through the brain).
2. The crush side of the same goal.
3. The `router.models` proof (b4).
4. An eval-time audit that every unit running `llama-server` goes through the shared rule or is listed text-only with a reason.
5. A one-shot audit of every model directory on the box: a projector beside a file that nothing serves with it.
6. The `llamacpp-server` launcher in `ai-stack.nix`, which names its model's projector itself: bring it under the shared library or write down why it stays apart.
7. A clean-path PASS line for the projector leg (today it prints only when it finds a blind model).
8. A bounded wait-then-deploy script for agents (this session's `~/.cache/llama-mmproj/neg/wait-and-deploy.sh` is the prototype).
9. The three Hydra jobsets whose evaluation fails (section d7).

## d) TOTALLY FUCKED UP, or broken and not mine

**Mine**

1. **No unforced deploy was possible for five hours.** Ten attempts between 18:10:52 and
   21:42:59 on 2026-12-22 ended `code=12` within seconds; the only deploy of the evening
   (21:56:43, another session) was forced past two red entry gates and ended `code=3`. My two
   waits (20:32 to 21:52 and 21:55 to 23:00) found I/O pressure under 20% in about half of the
   146 polled minutes but never a trip-free hour: the guard tripped ten times between 20:09:54
   and 20:40:04, then at 21:39:28, 22:21 and 22:34. Severity: every agent deploy of the evening
   was refused or forced. Root cause: the trip-recency gate counts any trip in the last 60
   minutes, whatever it paused and however calm the box is now; nine of the ten early trips
   report "NO eligible headless tree matched the attribution", so they paused nothing and still
   closed the gate for an hour. Mitigation used: none by me (waiting); another session forced.
   Adjacent open rows: `docs/todo/pipeline.md` lines 1277 and 1325.
2. **A hollow selftest leg was in HEAD for six minutes, a red one for five more.** The stub
   counted the curl calls in a file under the leg's shared work directory and the count carried
   over from the legs before, so `endpoint-slow-then-lists` passed with the retry removed
   (`02c1b28d2`, 01:38). The next commit (`711cd4523`, 01:44) reset the file before the
   variable it depends on was assigned, so 24 of 50 legs failed; `db367eeb8` (01:49) carries
   the final script. The mutation proof found both. Severity: none now; the lesson is in e4.
3. **The session burned 146 minutes in two blocking waits** and was interrupted twice for its
   length. Severity: the owner's time. Cause: my choice (see "Could have been done better" 1).

**Not mine, seen this session**

4. **Generation 1081's battery failed 8 smoke checks** (`2026-12-22_21-56-43.log`): llama.cpp
   Embeddings `/health` 503 and `/v1/embeddings` unreachable; Monitor365 API and UI unreachable
   on port 3001; Hydra jobsets (d7); the crush wire capture (thinking and reasoning_effort
   expectations not met); Service Sanity CPU (llama-embeddings 105%, tq-agent-pool 102%); pim-sync
   `sync-contacts --live` exit 1; `bank-sync-readiness-gate` exit 1. Generation 1082's battery
   (01:03 to 01:38 on 2026-12-23) ended `code=0`. Whether the eight recovered or were skipped
   was not read.
5. **Tree checks red from other sessions:** `doc-counts` (README says 365 Gatus endpoints, the
   evaluation says 366), `deadnix` (`tests/test-overview.nix:31`, unused `ports`).
6. **kaby's llama module cannot be built with the server on:** its own assertion reads the model
   with `builtins.pathExists`, which is false for any `/var` or `/data` path in a pure
   evaluation, so `kaby.ai.enable = true` fails as written (noted in `docs/services/kaby.md`).
   Whether the host has the server on was not established.
7. **Three Hydra jobsets fail their evaluation** (battery line 1022): `flakes:systemnix-hosts`
   (the `filter` builtin at `jobs.nix:79`), `flakes:systemnix-evaluates` (an `//` operand),
   `flakes:systemnix-lint`. Root cause not investigated. If `kaby-evaluates` fails on d6, that
   is the same defect.
8. **`nix-import-lint` findings in files of other sessions:** two sops files referenced by
   tracked files but untracked (`forgejo-runner-broadwell.yaml`, `netbird-rpi3.yaml`).

## e) WHAT WE SHOULD IMPROVE

| # | What is suboptimal                                                                                                                                                      | Impact                                                                        | Suggested fix                                                                                                                                                                     |
| - | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1 | The trip-recency gate treats a trip that paused nothing like one that did, and ignores a long calm streak                                                               | ten refused deploys in one evening; agents wait for hours or the owner forces | accept "no new trip for 20 minutes and io PSI some avg10 under 20 and avg60 under 15 for that streak" as an alternative to 60 trip-free minutes; owner decision (rows 1277, 1325) |
| 2 | An agent that needs a deploy has two choices: block its turn for hours, or leave it                                                                                     | two interruptions this session                                                | `scripts/deploy-when-calm.sh --fire`: bounded wait for the entry gates, then the deploy in the foreground; and a session rule of one bounded wait, then close out                 |
| 3 | HTTP smoke probes fail a living service under a storm (router listing today; embeddings, Monitor365 and the CV render in the same battery; node-exporter on 2026-12-11) | deploys report `code=3` for healthy units                                     | one shared storm-aware retry for the smoke probes, on the pattern of the metrics gate                                                                                             |
| 4 | The auto-commit daemon commits each intermediate state, so a test edited in the main tree can be hollow in HEAD for minutes                                             | a false green leg was committed twice                                         | develop a leg and its mutant in a worktree and port both in one batch                                                                                                             |
| 5 | A clean projector leg prints nothing, so a battery log cannot show that it ran                                                                                          | readers cannot tell "ran and found nothing" from "never ran"                  | a PASS line "N listed with images, none text-only beside a projector"                                                                                                             |
| 6 | Check runs from a worktree were made with `--impure` and a `getFlake` expression, which hides `pathExists` assertions                                                   | one false green for an afternoon                                              | write the pure form (`nix build .#checks.<system>.<name>` from inside the tree) into `docs/agents/nix-flakes.md`; no assertion may read `/data` or `/var` through `pathExists`    |
| 7 | The agent tool shell has no `SECONDS` and other bash variables; a typed wait loop dies on its first comparison                                                          | one wasted attempt                                                            | wait loops under a real bash script; one line in the shell-trap list of `AGENTS.md`                                                                                               |
| 8 | The 41-file change has no commit message that says what it is ("auto-commit 41 changed file(s)")                                                                        | git history cannot explain the change; only the CHANGELOG does                | owner decision, question g1                                                                                                                                                       |

## f) Next tasks (33, ranked by impact)

| #  | Task                                                                                                                                            | Impact | Effort | Category      |
| -- | ----------------------------------------------------------------------------------------------------------------------------------------------- | ------ | ------ | ------------- |
| 1  | Send one synthetic image (a generated PNG with a coloured square, nothing private) to the loaded brain through ai-meter and read the answer     | High   | S      | Feature       |
| 2  | Read whether the crush model entries for the brain declare image input; make an image reach the brain through crush; pin it in `crushLensCheck` | High   | M      | Feature       |
| 3  | Decide and implement the calm-streak alternative for the trip-recency gate (e1)                                                                 | High   | S      | Pipeline      |
| 4  | Read Hydra's evaluation error for `kaby-evaluates`; if it is the `pathExists` assertion, repair the kaby module (d6, d7)                        | High   | S      | Bug           |
| 5  | Triage llama.cpp Embeddings: `/health` 503 and `/v1/embeddings` unreachable in two batteries                                                    | High   | M      | Bug           |
| 6  | Triage Monitor365 unreachable on port 3001 after the generation 1081 switch                                                                     | High   | S      | Bug           |
| 7  | `scripts/deploy-when-calm.sh --fire` (e2)                                                                                                       | High   | M      | Tooling       |
| 8  | Why the guard tripped ten times in thirty minutes without a matching process to pause; which processes caused it                                | High   | M      | Stability     |
| 9  | Read `kaby.ai.enable` on the real host and the reach of d6                                                                                      | Medium | S      | Bug           |
| 10 | Prove a `router.models` entry whose file has a projector beside it gets its line at start (b4)                                                  | Medium | S      | Quality       |
| 11 | Eval-time audit: every unit that runs `llama-server` goes through the shared rule or is listed text-only with a reason                          | Medium | S      | Quality       |
| 12 | One shared storm-aware retry for HTTP smoke probes (e3)                                                                                         | Medium | M      | Pipeline      |
| 13 | Crush wire capture smoke: thinking and reasoning_effort expectations not met                                                                    | Medium | S      | Bug           |
| 14 | pim-sync `sync-contacts --live` exit 1 at 22:20:52                                                                                              | Medium | S      | Bug           |
| 15 | `bank-sync-readiness-gate` exit 1 in the generation 1081 activation                                                                             | Medium | S      | Bug           |
| 16 | Service Sanity CPU: llama-embeddings at 105% of one core while idle is not expected; name the expected ones                                     | Medium | S      | Bug           |
| 17 | `git add -f` the two untracked sops files that tracked files reference (d8)                                                                     | Medium | S      | Cleanup       |
| 18 | One-shot audit of every model directory for a projector nothing serves with it                                                                  | Medium | S      | Quality       |
| 19 | Clean-path PASS line for the projector leg (e5)                                                                                                 | Low    | S      | Observability |
| 20 | Write the pure check form from a worktree into `docs/agents/nix-flakes.md` (e6)                                                                 | Medium | S      | Documentation |
| 21 | Add the tool-shell `SECONDS` fact to `AGENTS.md` (e7)                                                                                           | Low    | S      | Documentation |
| 22 | The `llamacpp-server` launcher: under the shared library, or a written reason (c6)                                                              | Low    | S      | Cleanup       |
| 23 | Check that the deploy log names the force in one banner line (`DEPLOY_FORCE_PRESSURE=N`); add it if missing                                     | Low    | S      | Observability |
| 24 | kaby: first boot, deploy, and the live `ExecStart` of its llama unit (b3)                                                                       | Medium | M      | Feature       |
| 25 | Runbook `docs/services/llama-chat.md`: a three-command "verify live" recipe (unit file, `models.ini`, listing) if it is not there               | Low    | S      | Documentation |
| 26 | `doc-counts`: README 365 against 366 Gatus endpoints (d5)                                                                                       | Low    | S      | Documentation |
| 27 | `deadnix`: unused `ports` in `tests/test-overview.nix:31` (d5)                                                                                  | Low    | S      | Cleanup       |
| 28 | A sweep of the 105 worktrees under `~/.cache/` that `git worktree list` showed at 01:55, each by its own session                                | Low    | S      | Cleanup       |
| 29 | Copy the proofs under `~/.cache/llama-mmproj/` (`final.diff`, `fix.diff`, `proof.log`) to a place that survives a lost disk if they must        | Low    | S      | Cleanup       |
| 30 | `docs/status` cadence: count the unarchived reports against the two thresholds in the next docs-health pass                                     | Low    | S      | Documentation |
| 31 | Read whether generation 1082's battery skipped or passed the eight failures of 1081 (d4)                                                        | Medium | S      | Bug           |
| 32 | A per-leg state reset rule for selftest stubs, one line in `docs/CONTRIBUTING.md`                                                               | Low    | S      | Documentation |
| 33 | A short session rule for blocked deploys: one bounded wait, then close out (e2)                                                                 | Medium | S      | Process       |

## g) Questions only the owner can answer

1. **Commit messages.** My harness forbids a commit unless you say "commit", so the daemon gave
   this 41-file change "auto-commit 41 changed file(s)"; the only description of it is the
   CHANGELOG entry. For a finished change of this size, do you want me to commit it myself with
   a real message (under the daemon-pause lease), or is the daemon's message plus the CHANGELOG
   the record you want?
2. **The deploy gate.** Tonight no unforced deploy was possible for five hours on a box that
   was calm for long stretches, and the one deploy was forced. Do you want the calm-streak
   alternative for the trip-recency gate (e1), or should the gate stay as it is and agents
   leave deploys to you when the window does not come?
3. **When a deploy is blocked,** do you prefer that I stop after one bounded wait (about 30
   minutes) and report "in tree, live from the next deploy", or that I keep the session alive
   until a window opens? Tonight I waited 146 minutes and you interrupted the session twice.

## Harvest

- Added at authoring time: sub-item (7) on the decision row of `docs/todo/ai-stack.md`
  ("Qwen4 brain swap ..."), naming the follow-ups f1, f2, f10 and f11 with a link to this report.
  The row is a decision row, so no queue one-liner belongs to it and the open-row count is
  unchanged.
- Deliberately not harvested, because a row exists: f3 (adjacent: `docs/todo/pipeline.md`
  lines 1277 and 1325).
- Deliberately not harvested, because they are other sessions' findings listed here for their
  next pass: f4 to f9, f13 to f17, f26, f27, f31. They belong to `docs/todo/ai-stack.md`,
  `docs/todo/services.md` and `docs/todo/pipeline.md` (Hydra's runbook is `docs/services/hydra.md`).
- Deliberately not harvested, because they are small and unranked until the owner answers g1
  and g2: f7, f12, f19 to f25, f28 to f30, f32, f33.
