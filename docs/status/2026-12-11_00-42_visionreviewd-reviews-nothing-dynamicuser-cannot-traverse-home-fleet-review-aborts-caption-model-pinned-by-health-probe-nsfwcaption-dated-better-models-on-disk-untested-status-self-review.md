# visionreviewd reviews nothing: four dead layers, a dated NSFW caption model used as a UI reviewer, better models already on disk (untested)

_Point-in-time snapshot. When superseded, annotate, do not rewrite._

- **Reported:** 2026-12-11 00:42 CET (`date`)
- **Pinned:** SystemNix `d5add21ab` (clean tree at report time) · vision-review-agent `d470d54` (4 dirty files from another session, see section 5)
- **Session type:** read-only investigation and design answers. No repo file was edited before this report, nothing committed, nothing deployed, no sudo.
- **Self-review:** the owner asked for the self-review inside this report, so section 10 holds the twelve brutal-self-review questions. No separate `docs/reviews/*.html` was written.

## Scope line

**Verified here** (every line below is a command run in this session as unprivileged user `lars`):

- Process identity and lifetime of PID 3663128: `/proc/3663128/{stat,status,cgroup,cmdline}`, `date -d @…`, the unit journal for `llama-vlm-cap.service`.
- Model identity and lineage: the Hugging Face model API for `GitMylo/nsfwcaption-qwen3-vl-8b-v3-gguf` (created 2026-01-26, base `Qwen/Qwen3-VL-8B-Instruct`) and the author's model list.
- Consumers: `rg` over the SystemNix tree, `/etc/visionreviewd/config.json`, `~/.config/visionreviewd/websites.json`, the vision-review-agent sources and docs.
- Live quality: two real inference requests through `127.0.0.1:8128` with the daemon's exact prompt (section 2, F6).
- Daemon state: the full `visionreviewd` unit journal (1626 lines, first entry 2026-12-03 14:21:54), `/proc/3581621/status`, `namei -m`, `systemctl --user list-timers`, `ss -ltnH`.
- Idle mechanism: `modules/nixos/services/llama-vlm.nix`, `_llama-idle-activity.nix`, indexed bridge lines (`MESSAGE_ID=`) over a 2-hour window, the exact-unit task count since the backend started.
- Fleet timers: `~/.local/state/site-monitor/fleet-review.log`, `stat` on the binary path, `scripts/review-fleet.sh`, `scripts/vision-stack-up.sh`.
- Local model inventory: `ls`, `find`, `du` under `/data/models`, `/data/ai/models/jan`, `/data/ai/cache/huggingface/hub`.
- Capture set: `magick identify` over all 128 PNGs, file mtimes.

**NOT verified here:**

- No model comparison was run. `MemAvailable` was 22.9 GB with 38 GB swapped, so no second model was loaded. Every ranking in section 8 is a hypothesis.
- The resident footprint of the caption model (about 9 to 13 GB) is inherited from two documents, not measured (F7).
- The no-op root cause (F3) follows from the permission chain; it was not proven by giving the daemon access.
- The restart of PID 3663128 at 21:51:28 on 2026-12-07 was attributed to the generation-1042 activation by timing only; the deploy log was not read.
- That SystemNix builds `visionreviewd` from the flake input is a claim read in `docs/services/visionreviewd.md`, not an eval.
- The divergence numbers in section 7 (0.875, 0.613, 0.546, 5 of 14) are read from the vision-review-agent divergence report, not recomputed.
- Whether the Immich NSFW-audit stack still uses the `cap` server outside the tree: unknown. The grep covers the SystemNix tree only.
- What the 2026-11-03 masterplan says about this pipeline beyond one row (S-1933): not read.
- Whether the November and October fleet-review runs failed on anything after the freshness guard: the log holds one abort line per run.

## 1. What was asked and what was answered

| # | Owner question                                                                                      | Answer given                                                                                                                   | State                            |
| - | --------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------ | -------------------------------- |
| 1 | Who spawned PID 3663128?                                                                            | systemd (PID 1), unit `llama-vlm-cap.service`, started 2026-12-07 21:51:28                                                     | done                             |
| 2 | Is `nsfwcaption-qwen3-vl-8b-v3` so-so and outdated? What is it for? Better model on disk? Download? | Dated and mismatched; used only by `visionreviewd`; four younger models with vision projectors are on disk; no download needed | assessment done, comparison open |
| 3 | How could we leverage `/home/lars/.local/share/vision-review-agent` more?                           | Five proposals, plus the finding that the pipeline currently reviews nothing                                                   | proposals only, unratified       |
| 4 | How would an improvement on one site reach the others?                                              | Fleet section leaderboard with routing by section type, on top of ADR 0001                                                     | proposal only, unratified        |

## 2. Findings with evidence

| #   | Claim                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         | Evidence                                                                                                                                                                                                                                                                                                                                                                                      | Confidence                                                                                                                                      |
| --- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| F1  | PID 3663128 is `llama-server` (llama-cpp 1.1.0, HIP build) with `NSFWCaption-v3-Qwen3-VL-8B-Q8_0.gguf` and its projector, flags `--gpu-layers all --load-mode none --parallel 1 -c 8192`, parent PID 1, cgroup `/system.slice/llama-vlm-cap.service`, started 2026-12-07 21:51:27, alive at 00:42 on 2026-12-11                                                                                                                                                                                               | `/proc/3663128/stat` (PPid 1, starttime 45778593), `/proc/3663128/cgroup`, `pgrep -af llama-server` through `scripts/redact-argv.sh`                                                                                                                                                                                                                                                          | measured                                                                                                                                        |
| F2  | The model took 19 min 23 s to load: `load_model: loading model` at 21:51:28.570, `loaded multimodal model` at 22:10:51                                                                                                                                                                                                                                                                                                                                                                                        | `journalctl -u llama-vlm-cap.service`, captured once to `~/.cache/vlm-ab/cap-load.log`                                                                                                                                                                                                                                                                                                        | measured, cause unknown                                                                                                                         |
| F3  | `visionreviewd` has never reviewed a view as a systemd unit. 1060 `review pass complete` lines since 2026-12-03, 1073 lines carrying `views=0` (the 13 extra are the unhealthy-endpoint lines of 02:22 and 04:02 on 2026-12-10), 0 lines with nonzero views, reviewed or compared                                                                                                                                                                                                                             | `journalctl -u visionreviewd -q` piped to `grep -c` (pipe form; an empty read is not evidence, so the 1060 completions are the known positive)                                                                                                                                                                                                                                                | measured                                                                                                                                        |
| F4  | Cause of F3: the unit runs as `DynamicUser` (uid and gid 62003, no supplementary groups) and `/home/lars` is `drwx------`, `.local`, `share` and `vision-review-agent` are `drwxr-x--- lars:users`. The 17 configured globs under that path match 128 PNGs on disk, none reachable by the daemon                                                                                                                                                                                                              | `/proc/3581621/status`, `getent group users` (gid 100), `namei -m`, `find` (120 files in 15 dirs of 8, plus `cmdguard` 4 and `typespec-asyncapi` 4), `nixos/visionreviewd.nix:105` and `:113`                                                                                                                                                                                                 | deduced from DAC, not proven by a fix                                                                                                           |
| F5  | The daemon's output is walled off too: `/var/lib/visionreviewd` resolves through `/var/lib/private` (`drwx------ root`), `Permission denied` for `lars`. The review template tells an agent to read the file                                                                                                                                                                                                                                                                                                  | `namei -m /var/lib/visionreviewd`, `ls`                                                                                                                                                                                                                                                                                                                                                       | measured                                                                                                                                        |
| F6  | Quality of the current model on its real task (daemon prompt, atomicwrite `Home--light--desktop`, 2026-12-10 22:40:32 to 22:41:46): full page 1440x5364 gave 51.9 s, 4305 prompt tokens, 272 output tokens, score 6/10; a 1440x1100 crop gave 21.9 s, 1776 prompt tokens (240 cached), 256 output tokens, score 8/10. Both missed the truncated install command (`go get github.com/larsartmann/go-atomic-`, cut off in the capture); the crop run misread the metric label `~27 GiB/s hash` as `~27 KB size` | `~/.cache/vlm-ab/probe.sh` (curl and jq 1.8.2 by absolute path, `HTTP 200` twice), the server's own `print_timing` lines, the capture viewed at 1280 px width                                                                                                                                                                                                                                 | measured, one page, one sample each                                                                                                             |
| F7  | The backend served zero inference requests from its start until F6, yet never idled. `visionreviewd`'s health probe (`GET /v1/models`) opens a bridge on `:8128` every 10 minutes (22:02:06, 22:12:06, 22:22:06, about 5.6 s each); the idle check's freeze-#56 leg counts any bridge line inside the 2 h keep-alive as activity                                                                                                                                                                              | `journalctl -u llama-vlm-cap.service --since '2026-12-07 21:51:00' -q \| grep -c 'processing task'` gave 0 before F6 (control: the `load_model` line is in the same capture); `journalctl --since '2 hours ago' MESSAGE_ID=<8 ids>` filtered on `llama-vlm-cap@`; `idleCheck` in `llama-vlm.nix`; `internal/reviewd/health.go`; daemon journal lines `pass skipped, model endpoint unhealthy` | measured; the 9 to 13 GB figure is inherited (`docs/activation/site-fleet-ops.md:97`, soak row in `docs/status/tasks/2026-12-05_17-05_…md:215`) |
| F8  | The monthly fleet review never completed. Log: 2026-09-20 `ABORT: canary request failed`, 2026-10-01, 2026-11-01 and 2026-12-01 `ABORT: visionreviewd binary older than sources - rebuild first`. The binary `~/projects/vision-review-agent/visionreviewd` no longer exists                                                                                                                                                                                                                                  | `tail` of `~/.local/state/site-monitor/fleet-review.log`; `stat` (No such file); `scripts/review-fleet.sh:21` and `:55-61`; `systemctl --user list-timers` (LAST 2026-12-01 03:46:32, NEXT 2027-01-01)                                                                                                                                                                                        | measured                                                                                                                                        |
| F9  | Three more breaks wait behind F8: `review-fleet.sh:73` canaries port 8390, `~/.config/visionreviewd/websites.json` points at `http://127.0.0.1:8390/v1` with the `-hf` model id, nothing listens on 8390 (listeners: 8127, 8128, 8138), and `vision-stack-up.sh` would start a second, default-CPU `llama-server` on 8390 while the systemd server already serves the same model on 8128                                                                                                                      | `ss -ltnH`, `env jq` on both configs, `sed` of the script headers                                                                                                                                                                                                                                                                                                                             | measured; the CPU-build part is read from `LLAMA_SERVER="${VISION_LLAMA_SERVER:-llama-server}"`                                                 |
| F10 | Two configs describe one fleet: system `/etc/visionreviewd/config.json` (17 projects, alias id, `:8128`) and user `~/.config/visionreviewd/websites.json` (17 projects, `-hf` id, `:8390`, dated 2026-09-20)                                                                                                                                                                                                                                                                                                  | `env jq` on both files                                                                                                                                                                                                                                                                                                                                                                        | measured                                                                                                                                        |
| F11 | The site inventory is hand-maintained in five places: SystemNix `visionreviewdSites` (17, generates the daemon config at `configuration.nix:492-496`), `shoot-sites.sh` (17), `family-redeploy.sh` (14), `family-a11y-guard.sh` (14), `site-monitor.sh` (19)                                                                                                                                                                                                                                                  | awk count of quoted entries in each list                                                                                                                                                                                                                                                                                                                                                      | measured                                                                                                                                        |
| F12 | All 128 captures are full pages: none is 1000 px tall or less, 12 are 1001 to 2000, 48 are 2001 to 4000, 68 are over 4000, the tallest is 412x9532. All date from 2026-09-19 (44) and 2026-09-20 (84)                                                                                                                                                                                                                                                                                                         | `magick identify -format '%w %h\n' */*.png`, `find -printf`                                                                                                                                                                                                                                                                                                                                   | measured                                                                                                                                        |
| F13 | The 138 review files on disk are from manual passes: 10 dated 2026-08-18, 128 dated 2026-09-19. 24 carry a score line: 10 (7), 8 (5), 7 (3), 9 (1), 5 (7), 3 (1). One comparison file reads "heavily distorted … Score: 0/10"                                                                                                                                                                                                                                                                                 | `find -printf` on `~/.local/share/vision-review-agent/reviews`, `grep -rhoE '^Score: [0-9]+/10'`                                                                                                                                                                                                                                                                                              | measured                                                                                                                                        |
| F14 | Four models younger than the caption model, each with a vision projector, are on disk (table in section 4). The llama-chat child (PID 72290, Qwen3.6-35B-A3B) runs without `--mmproj`                                                                                                                                                                                                                                                                                                                         | `ls`, `find -iname '*mmproj*'`; `tr '\0' '\n' < /proc/72290/cmdline \| grep -c -x -- --mmproj` gave 0, control on `/proc/3663128` gave 1                                                                                                                                                                                                                                                      | measured; none was loaded or tested for vision                                                                                                  |
| F15 | Host state, not attributed by this session: at about 22:15 `MemAvailable` 22.9 GB, swap used 38.4 GB of 65.0 GB, io PSI some avg300 17.5; at 00:42 `MemAvailable` 28.4 GB, swap used 45.5 GB, io PSI some avg10 23.88, avg60 30.33, avg300 38.20                                                                                                                                                                                                                                                              | `/proc/meminfo`, `/proc/pressure/io`                                                                                                                                                                                                                                                                                                                                                          | measured, cause unknown                                                                                                                         |

## 3. a) FULLY DONE

Investigation only. Nothing was built, fixed or deployed.

1. **PID 3663128 attributed** (F1). Scope: read-only `/proc` and journal reads.
2. **Model identified and dated.** `GitMylo/nsfwcaption-qwen3-vl-8b-v3-gguf`, created 2026-01-26, fine-tune of `Qwen/Qwen3-VL-8B-Instruct`, title-only model card, 14 likes, 1527 downloads. The author's later line is `nsfwvision-v4` and `-v5` on Qwen3.5-9B (2026-03-31 and 2026-04-03; the v5 GGUF has 4998 downloads). Evidence: Hugging Face model API, fetched twice.
3. **Consumer map drawn** (F10): in the SystemNix tree the only consumer is `visionreviewd` (`configuration.nix:495-496`). The `llama-vlm.nix` header names the model the caption half of the September Immich NSFW-audit stack.
4. **The mismatch is on record in the owning repo.** The 2026-08-16 report asks "I cannot judge whether that is really the right production reviewer for your UI goldens"; the 2026-08-18 report asks "is nsfwcaption-qwen3-vl-8b the long-term model choice". Both are owner questions; no answer is recorded in the files read.
5. **Live quality probe executed** (F6) through `~/.cache/vlm-ab/probe.sh`, two `HTTP 200` answers.
6. **Four dead layers characterised with evidence** (F3, F5, F7, F8, F9).
7. **Local model inventory with projector presence** (section 4).
8. **Planning pre-read for the touched areas, done late:** `docs/todo/stability.md:61` (probe versus idle-TTL treadmill, `[blocked:push]`), `docs/todo/ai-stack.md:45`, `:139`, `:169`, `:213`, `docs/todo/services.md:759` (soak the HM fleet timers), masterplan v3 row S-1933 (gated), and the ratified io-perf plan of 2026-12-10 02:42, whose A06 covers the `llama-vlm-cap-idle` journal reads (3.8 to 4.6 GiB per run). F7 does not conflict with A06; it names the reason that check is moot for `cap`.

## 4. b) PARTIALLY DONE

1. **Model assessment.** Done: identity, lineage, purpose, one-page probe. Open: comparison against the on-disk alternatives. Blocker: memory headroom (F15). Effort: S once a calm window exists (harness ready).
2. **Local inventory.** Done: presence and size. Open: whether each projector loads on llama-cpp 1.1.0, and quality. Effort: M.

| Model                                                                      | Weights + projector    | State                                                                                                            |
| -------------------------------------------------------------------------- | ---------------------- | ---------------------------------------------------------------------------------------------------------------- |
| Qwen3.6-35B-A3B `Q4_K_P` + `mmproj-f16`                                    | 23.4 + 0.9 GB          | the llama-chat model; its running server mounts no projector; stable as a text server only, vision untested here |
| Gemma-4-E4B Q8 (`Uncensored … Aggressive`) + `mmproj`                      | 8.1 + 1.0 GB           | served by `llama-vlm-e4b` (`:8127`), currently unloaded                                                          |
| Gemma-4-12B QAT `Q4_K_M` (`Uncensored … Balanced`) + projector + MTP heads | 7.4 + 0.2 + 0.25 GB    | unused                                                                                                           |
| Qwen3.6-27B `Q4_K_P` + `mmproj-f16`                                        | 17.5 + 0.9 GB          | unused                                                                                                           |
| Qwen4-35B-A3B `Q5_K_M` (two shards) + projector                            | 43.7 + 0.9 GB          | downloaded 2026-12-09, untested                                                                                  |
| Sing VL S1 4B (transformers, on Qwen3.5)                                   | 9.1 GB                 | a decision model (choice, yes/no probability, score levels), not a captioner; has its own venv                   |
| SmolVLM-256M                                                               | 0.5 GB                 | toy size                                                                                                         |
| gemma-4-26B-A4B directories                                                | 1.2 GB, 14.1 GB `.tmp` | incomplete, unusable                                                                                             |

3. **Root cause of the no-op** (F4). Established by the permission chain. Open: proof by change. Effort: S.
4. **Resident footprint of the pinned model.** Inherited only. Effort: S to measure (needs root for the amdgpu debugfs, or the `load_tensors` lines at higher verbosity).
5. **Design proposals** (owner questions 3 and 4). Drafted in the chat answer, restated in section 7. Open: owner ratification, and a trial on one site. Effort: M to L.

## 5. c) NOT STARTED

1. Every fix in section 8. Reason: the owner asked questions and then ordered report-then-wait.
2. **Harvest of this report's follow-ups** into `TODO_LIST.md` and the domain libraries. Deliberately not done, see section 12.
3. **Entry for this report in `docs/status/README.md`.** The file is a prepend log of "Live pool addendum" blocks, but the newest report there (2026-12-10 22-18) has none either, so the step is practice, not a gate. Not done: shared hot file, owner said wait.
4. **Runbook text:** `docs/services/visionreviewd.md` (16 lines) does not say that the daemon is blind; `docs/services/llama-rag.md` is the vision servers' doc surface and does not say the health probe keeps `cap` resident.
5. **vision-review-agent HEAD `d470d54` carries 4 dirty files that are not from this session:** `cmd/visionreviewd/commands.go`, `go.mod`, `go.sum`, `vendorHash.nix`. Not inspected beyond their names.

## 6. d) TOTALLY FUCKED UP

1. **The daemon is a blind loop.** Severity: the feature does not exist in effect. Since activation it has produced zero reviews while logging `review pass complete` as INFO every 10 minutes (about 150 lines a day). Root cause: F4 on the input side, F5 on the output side. Mitigation: none live. The manual passes of 2026-08-18 and 2026-09-19 are the only reviews that exist.
2. **A model is held in GPU memory for nothing.** Severity: about 9 to 13 GB of GTT (inherited figure) pinned since 2026-12-07 on a host that had 38 GB in swap at 22:15. Root cause: F7, a health probe that is traffic. Mitigation: none. The same probe kept the model resident for the same reason during the freeze-#56 boot, where the alternative (unload, reload) was worse.
3. **The monthly cycle has four breaks in series** (F8, F9). Severity: no capture and no review since 2026-09-20. Root cause: the cycle was written for the user-space llama-server on port 8390 and was not updated when SystemNix activation moved the model to the socket-activated server on 8128. Mitigation: none.
4. **The reviewer is the wrong model and is fed thumbnails.** Severity: every score on record is low information. Root cause: a caption fine-tune chosen because it was on disk, plus full-page captures up to 412x9532 (F6, F12, F13). Mitigation: none.
5. **Scores are not comparable.** The same page scored 6/10 as a full page and 8/10 as a crop. Any fleet table built on the current `Score:` line compares page lengths.
6. **Green by log shape.** Each broken layer reports success: `review pass complete`, `Deactivated successfully` on the idle check, `site-monitor` healthy next to a dead `fleet-review`. Nothing measures the product (a written review).
7. **Stale statements found on the way** (each read, not re-derived):
   - `README.md:124` and the comment at `platforms/nixos/system/configuration.nix:1660-1663` call the vision servers CPU; `accelerator = "igpu"` is set in the same block and the live process has `--gpu-layers all`.
   - `configuration.nix:1703-1704` says "CPU-only".
   - `nixos/visionreviewd.nix:112` says `ProtectHome = "read-only"` keeps "a config file under /home readable"; false for a `0700` home with `DynamicUser`.
   - vision-review-agent `TODO_LIST.md`: "Commit `family-redeploy.sh`" (the file is tracked), "Full-page captures: shoot script uses viewport-only shots" (`cdp-shoot.py` already uses `captureBeyondViewport`), and the score-calibration row names an ollama workload that must not be killed (Ollama was removed from this host on 2026-10-12).
8. **Session fuck-up: two whole-journal glob reads.** `journalctl -u 'llama-vlm-cap*'` and `-u 'llama-vlm-cap-idle*'` over 24-hour windows ran 2 min 20 s and 1 min 53 s. The module header documents that form as the one that read 72 GB in a run. Bytes read by mine: unknown. This session's own reads were in the same window as the io PSI reading of F15 and cannot be separated from it.

## 7. e) WHAT WE SHOULD IMPROVE

Process:

1. **Measure, then say "measured".** Two sentences in my chat answer were stronger than their evidence: "already stable on this iGPU" (true for text only) and "about 9 to 13 GB" (inherited). Fix: label every number as measured or inherited at the moment it is written.
2. **Journal discipline from the first command.** Exact unit names or indexed `MESSAGE_ID=` reads; never a unit glob on this host. Impact: item 8 above.
3. **`scripts/session-start-probe.sh` and the planning pre-read before designing.** Both were skipped and both were cheap. The pre-read done late found a ratified plan item (A06) adjacent to my advice.
4. **A no-op detector next to every daemon.** `visionreviewd` logged 1060 empty passes. A freshness stamp (last written review) with a Gatus check would have fired in September. This is the pim-sync lesson of 2026-12-07 again: watch a stamp the job advances, never its unit state.

Design:

5. **Put the whole fleet toolchain in one layer.** `shoot-sites.sh`, `review-fleet.sh` and `site-monitor.sh` run as user `lars`; only `visionreviewd` is a system unit with `DynamicUser`, which is exactly why it can neither read the captures nor hand its reviews to an agent. Options: (a) `BindReadOnlyPaths=` for the screenshots directory plus a readable reviews path (small, keeps the upstream module); (b) run the daemon as a user unit beside the other two timers (their TODO already wants a home-manager module for those). (b) removes both walls; (a) is the smaller change.
6. **A health probe must not be traffic.** Probe the socket unit state, or scan first and probe only when a pass has work. Resolves the `[blocked:push]` row in `docs/todo/stability.md:61` without the reload treadmill.
7. **One fleet manifest.** Five hand-maintained site lists and two configs (F10, F11) → one file that every script and the SystemNix config generation read.
8. **Capture per section, from the DOM.** Name sections in the file so the `View:` line says what is reviewed.
9. **Typed review output.** ROADMAP open question 6 (`{tag, severity, section, evidence}`), score per section, no score for "whole page".
10. **Let tools measure what they can.** Contrast, heading order and tab order come from axe; the model judges and prioritises.
11. **A decision model for A/B verdicts.** `Sing VL S1 4B` is on disk and returns calibrated probabilities for yes/no propositions. Use it for "is AFTER better than BEFORE" instead of a regex on prose.
12. **Propagation by rule, not by memory.** A shared-section improvement is done when it is a guard rule, a sweep and a template default (section 1 of the chat answer, owner question 4).

## 8. f) Things to get done next (ranked by impact)

Impact: Critical / High / Medium / Low. Effort: S (under 30 min), M (30 min to 2 h), L (over 2 h). This is a brainstorm list per the status-report skill, not a commitment list; items 1 to 4 are the ones that make the rest meaningful.

Unblock:

| #  | Task                                                                                                                                                                                                                   | Repo                           | Impact   | Effort | Category      |
| -- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------ | -------- | ------ | ------------- |
| 1  | Make the captures reachable and the reviews readable for the daemon (section 7, item 5: option a now, option b as the direction); proof is a pass with `views=128` and a review file an agent can open                 | vision-review-agent, SystemNix | Critical | S      | Bug           |
| 2  | Point `review-fleet.sh` at the Nix-built `visionreviewd` (binary path passed by the SystemNix user-unit wrapper) and drop the checkout-binary freshness guard                                                          | vision-review-agent, SystemNix | Critical | S      | Bug           |
| 3  | Move the monthly cycle onto the socket-activated server: canary and `websites.json` on `:8128` with the alias id, or retire `websites.json` for the system config; `vision-stack-up.sh` must not start a second server | vision-review-agent            | Critical | S      | Bug           |
| 4  | Stop the health probe from keeping the model resident (scan first, probe only with work; or probe unit state) and verify by an idle stop inside `keepAlive`                                                            | vision-review-agent, SystemNix | High     | S      | Bug           |
| 5  | Run the reviewer comparison on three sections of three sites (current model, Qwen3.6-35B-A3B with projector, Gemma-4-E4B) in a calm memory window; write the table before choosing                                     | SystemNix                      | High     | M      | Decision      |
| 6  | Swap the reviewer to the winner of 5 (config source at `configuration.nix:495` plus the `llama-vlm` server entry); keep `cap` only if the NSFW-caption role is still wanted                                            | SystemNix                      | High     | M      | Feature       |
| 7  | If `cap` is retired: remove the server entry, the alias, its idle timer and the HF snapshot path; update `README.md:124` and `FEATURES.md`                                                                             | SystemNix                      | Medium   | S      | Cleanup       |
| 8  | Add a freshness stamp for the review pipeline (last review written) and a Gatus check on it, plus an alert when N passes find 0 views while PNGs exist                                                                 | vision-review-agent, SystemNix | High     | S      | Feature       |
| 9  | Fix the stale CPU statements (`README.md:124`, `configuration.nix:1660-1663`, `:1703-1704`) and the false comment at `nixos/visionreviewd.nix:112`                                                                     | SystemNix, vision-review-agent | Low      | S      | Documentation |
| 10 | Write the llama-vlm runbook that `docs/todo/ai-stack.md:139` asks for, including the probe keep-alive behaviour                                                                                                        | SystemNix                      | Medium   | M      | Documentation |
| 11 | Add the cause to `docs/todo/services.md:759` (fleet timer soak) and to `docs/todo/stability.md:61` (treadmill): the daemon reviews nothing, so the treadmill buys nothing today                                        | SystemNix                      | Low      | S      | Documentation |

Capture:

| #  | Task                                                                                                                                          | Repo                | Impact | Effort | Category |
| -- | --------------------------------------------------------------------------------------------------------------------------------------------- | ------------------- | ------ | ------ | -------- |
| 12 | Capture per section from the DOM (header, hero, install, metrics, code, features, footer) plus viewport shots; section name in the file name  | vision-review-agent | High   | M      | Feature  |
| 13 | Capture-quality gate: reject shots whose content covers less than a set share of the canvas, detect blank regions from scroll-reveal sections | vision-review-agent | Medium | M      | Feature  |
| 14 | Re-capture the fleet (shots are from 2026-09-19/20) and review with the new model per section; commit the baseline table                      | vision-review-agent | High   | M      | Feature  |
| 15 | Trigger a capture of one site after its deploy (hook in `family-redeploy.sh`) instead of relying on the monthly timer                         | vision-review-agent | Medium | M      | Feature  |
| 16 | Docs subpages and a dark-mode pass for all sites (open rows in the vision-review-agent TODO)                                                  | vision-review-agent | Medium | M      | Feature  |
| 17 | Hand the reviewer the axe facts for the same page as text                                                                                     | vision-review-agent | Medium | M      | Feature  |

Review contract and loop:

| #  | Task                                                                                                | Repo                | Impact | Effort | Category |
| -- | --------------------------------------------------------------------------------------------------- | ------------------- | ------ | ------ | -------- |
| 18 | Structured review output (ROADMAP question 6) and a JSON sidecar per view                           | vision-review-agent | High   | M      | Feature  |
| 19 | Fixed issue-tag list                                                                                | vision-review-agent | High   | S      | Design   |
| 20 | Score per section, never per full page                                                              | vision-review-agent | High   | S      | Design   |
| 21 | Route a confirmed issue to a task in the site's repo; define the trigger (new tag, score drop of N) | vision-review-agent | High   | M      | Feature  |
| 22 | Decision model for A/B verdicts (Sing VL S1 4B or Jev)                                              | vision-review-agent | Medium | M      | Feature  |
| 23 | Notify on a score drop of N or more (ROADMAP item)                                                  | vision-review-agent | Medium | S      | Feature  |
| 24 | Align the daemon interval with the capture cadence (10 min against a corpus that changes monthly)   | SystemNix           | Medium | S      | Quality  |
| 25 | Retention policy for the blob store and journal (ROADMAP item) before real passes start             | vision-review-agent | Medium | M      | Quality  |
| 26 | `visionreviewd doctor` as `ExecStartPre` (ROADMAP item)                                             | SystemNix           | Medium | S      | Quality  |

Cross-site propagation (owner question 4):

| #  | Task                                                                                                                                            | Repo                               | Impact | Effort | Category      |
| -- | ----------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------- | ------ | ------ | ------------- |
| 27 | One fleet manifest consumed by every script and by the SystemNix config generation (replaces five lists and two configs)                        | vision-review-agent, SystemNix     | High   | M      | Quality       |
| 28 | Fleet section leaderboard: site x section x score x tags, generated by `review-fleet.sh`                                                        | vision-review-agent                | High   | M      | Feature       |
| 29 | Improvement trigger: a section score jump between two captures emits an improvement record (section type, before and after blobs, compare text) | vision-review-agent                | High   | M      | Feature       |
| 30 | Routing rule written down: shared sections (`LandingLayout.astro`, `global.css`, tokens) become guard rule plus sweep; the hero stays local     | vision-review-agent                | High   | S      | Design        |
| 31 | Turn each confirmed shared-section fix into a `family-a11y-guard.sh` rule and run `--check` in one pilot repo's CI (open row there)             | vision-review-agent, one site repo | High   | M      | Quality       |
| 32 | Token completeness: 9 of 14 repos lack `--color-on-accent`; add the guard rule and run the sweep                                                | vision-review-agent, 14 repos      | High   | S      | Bug           |
| 33 | Land shared improvements in `website-template` so new sites inherit them; post-clone guard run                                                  | website-template                   | Medium | S      | Feature       |
| 34 | One learning entry per improvement (found where, ported where, verified by which re-review)                                                     | vision-review-agent                | Medium | S      | Documentation |

Hygiene noticed on the way:

| #  | Task                                                                                                                     | Repo                | Impact | Effort | Category      |
| -- | ------------------------------------------------------------------------------------------------------------------------ | ------------------- | ------ | ------ | ------------- |
| 35 | Measure the resident GTT of the caption backend and record the method                                                    | SystemNix           | Low    | S      | Documentation |
| 36 | Explain the 19-minute model load of 2026-12-07 (F2)                                                                      | SystemNix           | Low    | M      | Bug           |
| 37 | Decide keep or retire for `llama-vlm-e4b` together with item 7 (no in-tree consumer found by grep; not verified further) | SystemNix           | Medium | S      | Decision      |
| 38 | The case-duplicate cache directories `models--GitMylo--…` and `models--GitMyLo--…`: keep the complete one                | local disk          | Low    | S      | Cleanup       |
| 39 | Tick the three stale vision-review-agent TODO rows named in section 6, item 7                                            | vision-review-agent | Low    | S      | Documentation |
| 40 | Host memory and IO at report time (F15): 45.5 GB swapped and io PSI some avg300 38% at 00:42; attribute                  | SystemNix           | High   | M      | Bug           |

## 9. g) Questions only the owner can answer

1. **Is the always-on daemon wanted at all?** I tried to infer it from the config: a 10-minute system daemon plus a monthly user timer, two designs for one job. I cannot tell which one you meant to keep. Should the daemon stay (and get items 1 to 4), or should review run only on demand after a deploy or once a month, with the system unit retired?
2. **May the reviewer be a stock instruct model, and is the NSFW-caption role still wanted?** Every Gemma-4 and Qwen3.6 build on disk is an uncensored tune, which a UI reviewer does not need and which can cost instruction discipline. The tree shows no consumer of `cap` besides `visionreviewd`. May I download a stock instruct VLM with projector (about 10 to 25 GB) for the reviewer, or is "uncensored tunes only" a standing rule, and does the Immich caption job still exist?
3. **How far may the loop write?** A review that mints tasks or pull requests in 14 site repos is a different product from a report you read. Should the pipeline stop at the markdown and the leaderboard, or may it create tasks in the site repos (and by which channel: the TODO queue here, or the task pool)?

## 10. Self-review (the twelve questions)

**1. What did you forget?**

- `scripts/session-start-probe.sh` and the NOW block: never run. The session opened with a one-line PID question and I never went back.
- The planning-layer pre-read before designing: done at report time, hours after the design answer. Cheap, and it found the ratified A06 item next to my advice.
- The output side of the daemon (F5): found only when writing this report. The chat answer named the input wall and not the output wall, and recommended a fix that would have produced reviews no agent can read.
- The 8390 split (F9, F10): also found at report time. The chat answer said "point `review-fleet.sh` at the Nix-built binary", which fixes one of four breaks.
- The keep-alive side effect of my own two requests: I sent them without saying first that they would appear in the backend's task log; recorded later in section 11.
- Registering the report and harvesting its follow-ups: deliberately not done (section 12), but the decision should have been stated in the answer that proposed the work.

**2. What is stupid that we do anyway?**

- A health probe every 10 minutes that is the only thing keeping a 9 to 13 GB model resident, for a daemon that has nothing to do.
- A reviewer chosen by what was on disk during an unrelated audit, with the doubt written down twice and never answered.
- Full-page captures of up to 412x9532 handed to an 8B model, then a fleet score read off them.
- Unit globs on a journal that this repo's own module header says cost 72 GB per read. I did it twice.
- "Success" defined as a log line. Three broken layers each log success.

**3. What could you have done better?**

- Read the module header before the first journal command; exact units only.
- Measured the footprint, or said "inherited" in the answer.
- Found F5 and F9 before recommending fixes: one `namei` and one `ss` would have done it.
- Answered "outdated?" in three lines and spent the time on the pipeline, which is the larger problem.
- Asked question 1 earlier: whether the daemon should exist decides most of the list.

**4. What could you still improve?** Section 8, in order. Items 1 to 4 first.

**5. Did you lie?** No sentence I wrote is false against what I had read. Three were stronger than their evidence:

- "My pick: Qwen3.6-35B-A3B … already stable on this iGPU" left out that this is true for text only and that vision on it is untested here.
- "roughly 9 to 13 GB of GTT" read as measured; it is quoted from two documents.
- "All 1060 passes … report `views=0`" is right, and hides that 13 other lines carry the same value because the endpoint was unhealthy; the precise count is in F3.
- In the first answer I wrote that the 21:51 start "matches the generation-1042 activation … i.e. the llama-vlm igpu flip". The timing matches; the cause is an inference I did not check against the deploy log.

**6. How can we be less stupid?** The no-op stamp (section 7, item 4), one fleet manifest (item 7), typed issues (item 9), and the habit of writing "measured" or "inherited" next to every number.

**7. Ghost systems** (a capability in the repo that nothing uses):

- `visionreviewd`: wired, enabled, blind. Value if integrated: the whole point of the repo.
- The projector files next to Qwen3.6-35B-A3B and Qwen3.6-27B: vision capability on disk, mounted by no server. Value: a reviewer two generations younger, already resident as text weights.
- `fleet-review.timer`: enabled, aborts every month. Value with items 2 and 3: the monthly baseline.
- `Sing VL S1 4B` with its venv: a calibrated decision model, unused by this pipeline.
- `family-a11y-guard.sh`: shipped, in no CI (its TODO says so).
- `review-fleet.sh` and `site-monitor.sh --json`: the flags exist, nothing reads them (its TODO says so).

**8. Are we in the scope-creep trap?** The owner widened the scope with questions 3 and 4. The creep is mine in the size of the answer: a 40-item list where four items unblock everything. The list is a brainstorm by the skill's own rule.

**9. Did we remove something that was useful?** Nothing was removed. Two requests were added to a model's task log (section 11).

**10. Split brains found:**

- Two configs for one fleet (F10), with different model ids and different ports.
- Five site lists (F11).
- README and comments say CPU; config and the live process say iGPU.
- The vision-review-agent TODO says viewport-only shots; the disk holds full pages.
- Two cache directories for one model, differing in the case of the author name.
- The idle check says "idle for 2 h"; the health probe redefines idle as "probed".
- Model identity in three shapes: a snapshot path (`-m`), an alias (`--alias`), an `-hf` id (two configs).

**11. Tests?** None written. The harness is a throwaway script under `~/.cache`. Two things would have caught the whole class automatically: an eval-time warning in SystemNix for any unit with `DynamicUser = true` whose config names a path under `/home/<user>`, and the runtime stamp of section 7, item 4. Neither exists.

**12. Inherited claims re-verified against their source?** Re-derived live: F1 to F15. Inherited and labelled: the footprint (F7), "SystemNix builds the package" (scope line), the divergence numbers, the ADR's reasons. Not re-read: the 2026-08-16 and 2026-08-18 reports beyond the quoted paragraphs, and the masterplan beyond row S-1933.

**Architecture review.** `DynamicUser` plus `ProtectHome = "read-only"` is sound for a daemon whose inputs and outputs live in its state directory, and wrong for one that reads a user's home and writes for user-space agents. The durable fix is to move the daemon into the same layer as the rest of the fleet toolchain, or its inputs and outputs out of the home. The idle check is a second place where a local fix (count probes as activity, freeze #56) became a permanent cost once the workload it protected disappeared.

## 11. Side effects of this session

- **Two inference requests** to the caption backend on 2026-12-10: task 0 at 22:40:32 (51.9 s), task 274 at 22:41:24 (21.9 s). They are the only `processing task` lines in that unit's journal since 2026-12-07 21:51. They reset the 2 h keep-alive until about 00:41; the backend was already resident through the probes, so nothing changed in practice.
- **Scratch, 1.6 MB in 11 files under `~/.cache/vlm-ab/`:** `probe.sh`, two request and two response JSON files, two `.b64` files, `crop.png`, the downscaled `atomicwrite-home-light-desktop.jpg`, and two journal captures (`cap-load.log` 16 lines, `reviewd.log` 1626 lines). Outside the repo.
- **Two outbound HTTPS reads** to `huggingface.co` (the model card at `…/raw/main/README.md` and `/api/models?author=GitMylo`), built from the repository id found in the local config. No credential was sent.
- **Two whole-journal glob reads** (section 6, item 8).
- **One typed command refused** by the yolo guard (`xargs`); no effect, redone without it.
- **Not touched:** any tracked file in either repo, any unit, any model, `/var/lib`, the TODO queue.

## 12. Harvest statement

**Deliberately not harvested:** the owner ordered report-then-wait, and a queue row here is dispatched by the task pool. Candidate rows, within the intake limit of three per session:

| Candidate | One-liner                                                                                                                                                                | Library                 |
| --------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------- |
| H1        | Make the `visionreviewd` captures reachable and its reviews readable: the DynamicUser cannot traverse `/home/lars` (`0700`), 1060 passes with `views=0` since 2026-12-03 | `docs/todo/ai-stack.md` |
| H2        | `fleet-review` aborts monthly: the checkout binary is gone, and the cycle still targets port 8390                                                                        | `docs/todo/services.md` |
| H3        | Run the reviewer comparison (Qwen3.6-35B-A3B with projector, Gemma-4-E4B, current) and swap the caption model                                                            | `docs/todo/ai-stack.md` |

Rows to amend rather than mint: `docs/todo/services.md:759`, `docs/todo/stability.md:61`, `docs/todo/ai-stack.md:139`. The rest of section 8 is ROADMAP or vision-review-agent material until questions 1 and 3 are answered.

## Addendum (2026-12-11 03:23)

Superseded in part by [2026-12-11_03-23_vision-review-fix-wave-fleet-review-chain-repaired-in-tree-daemon-health-gate-off-docs-caught-up-daemon-walls-and-reviewer-model-untouched-nothing-deployed-status-self-review.md](./2026-12-11_03-23_vision-review-fix-wave-fleet-review-chain-repaired-in-tree-daemon-health-gate-off-docs-caught-up-daemon-walls-and-reviewer-model-untouched-nothing-deployed-status-self-review.md), written after the owner's "fix all this" order. H2 is repaired in tree: the monthly cycle takes the Nix-built daemon binary, the port from `baseUrl`, and no longer starts a server. The daemon's health gate is switched off for this host (F7), and the stale CPU comments are corrected. H1 and H3 are untouched; both wait on the owner (the daemon's access model, the reviewer model). Nothing is deployed and no queue row was minted.
