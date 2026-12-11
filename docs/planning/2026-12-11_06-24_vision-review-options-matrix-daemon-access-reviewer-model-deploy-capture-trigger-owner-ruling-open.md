# Options matrix: vision review (daemon access, reviewer model, deploy, capture trigger)

**Written:** 2026-12-11 06:24 CET, HEAD `7711f636e`, live generation `system-1043` (installed 2026-12-08 19:00).
**What this is:** the decision material for the three questions in section 7 of the [second status report](../status/2026-12-11_03-23_vision-review-fix-wave-fleet-review-chain-repaired-in-tree-daemon-health-gate-off-docs-caught-up-daemon-walls-and-reviewer-model-untouched-nothing-deployed-status-self-review.md), plus one question upstream of them (what triggers a capture). The measurements come from the [first status report](../status/2026-12-11_00-42_visionreviewd-reviews-nothing-dynamicuser-cannot-traverse-home-fleet-review-aborts-caption-model-pinned-by-health-probe-nsfwcaption-dated-better-models-on-disk-untested-status-self-review.md). Nothing in this file changes the queue.
**State:** the fix wave is in tree, nothing is deployed.
**Premises, checked at 05:47:** live generation still `system-1043`; the live `fleet-review.service` carries neither new variable; the caption backend (PID 3663128) is up 3 days 8 h with 1.6 GB RSS; io PSI some avg10 90.65; `/data` has 241 GB free; 13 dirty files in the tree, all from other sessions. No probe and no deploy would pass in that window.

## 1. How the daemon reaches its inputs and outputs

| Option | Gives | Costs |
| --- | --- | --- |
| **1a** `BindReadOnlyPaths` for the screenshots, system unit stays `DynamicUser` | The daemon reads the 128 shots | Reviews still land in `/var/lib/private/visionreviewd` (`0700 root`), unreadable to agents, so a copy-out step is a second change. A same-path bind probably still stops at the `0700` `/home/lars` (unproven). Two configs and two site lists stay. Effort M. |
| **1b** User unit beside `site-monitor` and `fleet-review` | Both walls gone: reviews land in `~/.local/share/vision-review-agent/reviews/<site>`, where the 138 manual reviews already are. The binary and runtime-input plumbing is written in `home.nix` and eval-proven. | No system sandbox unless `hardenUser` is applied. The upstream NixOS module becomes unused on this host. Effort M. |
| **1c** Retire the daemon, keep the monthly cycle | Least code. `review-fleet.sh` runs `visionreviewd` once per month, and skip-seen keeps it incremental. | No review between monthly runs. Effort S. |

Pick: **1b**.

## 2. Reviewer model

Only the current model is measured: 6/10 on the full page (51.9 s) and 8/10 on a crop (21.9 s), one sample each. No other candidate has been loaded with its projector on llama-cpp 1.1.0.

| Option | Size | For | Against |
| --- | --- | --- | --- |
| **2a** Keep the caption model, review section crops | 0 | Best measured score per second | NSFW-caption fine-tune from 2026-01-26 doing UI review |
| **2b** Gemma-4-E4B Q8 (on disk, `:8127`) | 8.1 + 1.0 GB | Smallest; `llama-vlm-e4b` already serves it | "Uncensored Aggressive" tune; small-model text reading unproven |
| **2c** Gemma-4-12B QAT Q4_K_M (on disk) | 7.4 + 0.5 GB | Small, unused today | "Uncensored Balanced" tune; unproven |
| **2d** Qwen3.6-27B Q4_K_P (on disk) | 17.5 + 0.9 GB | Dense 27B | Slower than 2e per token (by architecture, not measured); uncensored tune |
| **2e** Qwen3.6-35B-A3B Q4_K_P (on disk) | 23.4 + 0.9 GB | 3B active, so fast; the llama-chat weights | Its running server mounts no projector, so it needs a second `llama-server`; uncensored tune |
| **2f** Download a stock instruct VLM with projector | 10 to 25 GB | Stock behaviour, no adult tune | WAN download; disk is fine, memory headroom is the limit |
| **2g** Two roles: keep `cap` for NSFW captions, add a reviewer | | Keeps the caption role | A second backend to serve |

Pick: crops in every case. Measure **2b**, **2c** and **2e** on three crops of one page in a calm window (about 40 GB free); take **2f** only if none beats 8/10. Take **2g** only if the caption role is used elsewhere.

## 3. Deploy

| Option | For | Against |
| --- | --- | --- |
| **3a** I fire `scripts/deploy-when-quiescent.sh --fire` when io PSI eases | Unattended; frees the backend the health probe pins (1.6 GB RSS plus its GTT share) | Carries other sessions' work: 13 dirty files now (miniflux, `deploy.sh`, kaby deploy, `configuration.nix`) plus their committed waves (kaby config, lock float). The script waits for a quiet tree itself. |
| **3b** You deploy | You pick the moment and the content | Your time |
| **3c** Hold and bundle with the 1b change into one switch | One activation instead of two | The backend stays pinned and the monthly cycle stays broken until then; no date pressure (next fire 2027-01-01) |

Pick: **3a**. If question 1 is answered now, **3c** saves one activation at the price of keeping that memory pinned.

## 4. What triggers a capture

All 128 shots are from 2026-09-19 and 20. Nothing captures today, so whichever unit runs would review 12-week-old images once and then wait.

| Option | Gives | Against |
| --- | --- | --- |
| **4a** Monthly only (the repaired cycle) | 17 sites, once a month | Up to 30 days between a change and its review |
| **4b** Monthly plus a capture after each `family-redeploy.sh` | A review follows each family deploy | One script to touch |
| **4c** Plus a hook in each site's own deploy | Freshest | 14 repos to touch |

Pick: **4b**.

## Answer format

Four letters, for example `1b 2e 3a 4b`.

## Steps that follow each answer

| Answer | Steps |
| --- | --- |
| 1a | Named mount target in the upstream module (`BindReadOnlyPaths`), a readable path for reviews, then a one-project pilot pass; mint the queue row (second report, section 6, item 1). |
| 1b | User unit in `platforms/nixos/users/home.nix` beside `fleet-review.service`, with `hardenUser`; drop the module import on this host; one-project pilot pass; mint the queue row. |
| 1c | Drop the module import and the generated system config; the monthly cycle is the only reviewer. |
| 2 | Probe in a calm window with about 40 GB free: `bash ~/.cache/vlm-ab/probe.sh <port> <model>`; raise `max_tokens` from 600 to at least 2500 for Gemma-4-E4B first; Qwen3.6-35B-A3B needs its own `llama-server` with `--mmproj`. Swap the reviewer to the winner. |
| 3a | `scripts/deploy-when-quiescent.sh --fire`. After the deploy: `systemctl is-active llama-vlm-cap.service` answers `inactive` within 2 h of the last request; `systemctl --user show fleet-review.service -p Environment` lists both variables; start `fleet-review.service` once by hand and read `~/.local/state/site-monitor/fleet-review.log`. |
| 4b | Capture hook in `scripts/family-redeploy.sh` (vision-review-agent). |
