# Options matrix: vision review (daemon access, reviewer model, deploy, capture trigger)

**Written:** 2026-12-11 06:24 CET, HEAD `7711f636e`, live generation `system-1043` (installed 2026-12-08 19:00).
**What this is:** the decision material for the three questions in section 7 of the [second status report](../status/2026-12-11_03-23_vision-review-fix-wave-fleet-review-chain-repaired-in-tree-daemon-health-gate-off-docs-caught-up-daemon-walls-and-reviewer-model-untouched-nothing-deployed-status-self-review.md), plus one question upstream of them (what triggers a capture). The measurements come from the [first status report](../status/2026-12-11_00-42_visionreviewd-reviews-nothing-dynamicuser-cannot-traverse-home-fleet-review-aborts-caption-model-pinned-by-health-probe-nsfwcaption-dated-better-models-on-disk-untested-status-self-review.md). Section 5 answers the owner's follow-up asked while this file was written (why the reviewer is not the llama-chat model and does not go through ai-meter). Nothing in this file changes the queue.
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

## 5. Why the reviewer is not the llama-chat model and does not go through ai-meter

Owner's question while this file was written. Short answer: history on both counts, not a design decision. The review was pointed at the only vision server that existed in September, and ai-meter was built four weeks later without a vision upstream or a reviewer client.

| Fact | Evidence |
| --- | --- |
| The vision servers were created on 2026-09-19 for the Immich NSFW audit: Gemma-4-E4B for verdicts, the caption model for captions. The website review reused the caption server in the same week. | `modules/nixos/services/llama-vlm.nix:4-6`; `platforms/nixos/system/configuration.nix`, block `vision-review-agent` ("Reviews the website-fleet screenshots with llama-vlm's caption model"); the captures are dated 2026-09-19 and 20 |
| `llama-chat.nix` arrived on 2026-10-08 and its router mode on 2026-12-06, so no chat model could have been the reviewer when the review was wired. | `git log --diff-filter=A` on the module; the module header at `llama-chat.nix:9` |
| The llama-chat server cannot read images as configured: its running child (PID 72290, Qwen3.6-35B-A3B Uncensored HauhauCS Aggressive) carries no `--mmproj`, and the module has no projector option. Not probed with an image request. | `/proc/72290/cmdline`, read on 2026-12-11 before 06:53: `--mmproj` count 0, control 1 on PID 3663128; `rg mmproj modules/nixos/services/llama-chat.nix` gives no match (control: `rg router` does) |
| The router keeps one model at a time (`--models-max 1`, live), so a vision preset would share the only slot with chat and with `bonsai-2.5-27b`. | `/proc/70869/cmdline`, same read; `configuration.nix`, entry `llama-chat.router.models` |
| ai-meter (origin 2026-10-16) has four upstreams: `zai`, `llama-chat`, `fastflowlm`, `llama-embeddings`. No vision backend. `visionreviewd` is not among its clients. | `modules/nixos/services/ai-meter.nix:45` and `:149-261`; `configuration.nix`, block `ai-meter.clients` |
| Nothing enforces the "every AI call" claim in the ai-meter header. A consumer joins by pointing its base URL at the proxy with a per-client key. | `ai-meter.nix:1-12` |
| The proxy would pass a review call: the request body is forwarded as sent (apart from the usage option on streaming requests, 128 MiB cap), the shots are 112 KB to 1.2 MB PNG, and `visionreviewd` accepts a `baseUrl` and an `apiKey`. Not tried. | ai-meter repo at `a63e190`: `internal/meter/usage.go:29`, `proxy.go:14`; `find` over the 128 screenshots; `internal/reviewd/config.go:35-36` |

The llama-chat model is an uncensored tune as well (Qwen3.6-35B-A3B Uncensored HauhauCS Aggressive, live command line), so "the llama-chat model" and "a stock instruct model" (2f) are different choices.

| Option | For | Against |
| --- | --- | --- |
| **5a** Keep direct calls to a vision socket | No change; the sockets unload when idle | The review stays unmetered, against the single-endpoint direction of 2026-10-27 |
| **5b** Route the reviewer through ai-meter | Tokens, latency, cold load and client attribution of the review in the dashboard, the same path `paperless-triage` and `inboxclean` use | One upstream entry plus a client key. The key is minted per boot and the daemon reads `apiKey` from a JSON file, so the unit must render its config at start (an upstream change, small under 1b). One probe call through the proxy first. Tokens meter at $0 unless `services.ai-meter.costs` has a row |
| **5c** Make the llama-chat router the reviewer backend (the chat weights with a projector) | One model for chat and review | `--models-max 1`: a 128-view pass holds the only slot or is swapped out by chat traffic. The projector would ride a raw preset key; whether the router accepts it there is unverified |

Pick: **5b** on top of any answer to question 2. **5c** only with a second model slot and a sandbox soak.

## Answer format

Five letters, for example `1b 2e 3a 4b 5b`.

## Steps that follow each answer

| Answer | Steps |
| --- | --- |
| 1a | Named mount target in the upstream module (`BindReadOnlyPaths`), a readable path for reviews, then a one-project pilot pass; mint the queue row (second report, section 6, item 1). |
| 1b | User unit in `platforms/nixos/users/home.nix` beside `fleet-review.service`, with `hardenUser`; drop the module import on this host; one-project pilot pass; mint the queue row. |
| 1c | Drop the module import and the generated system config; the monthly cycle is the only reviewer. |
| 2 | Probe in a calm window with about 40 GB free: `bash ~/.cache/vlm-ab/probe.sh <port> <model>`; raise `max_tokens` from 600 to at least 2500 for Gemma-4-E4B first; Qwen3.6-35B-A3B needs its own `llama-server` with `--mmproj`. Swap the reviewer to the winner. |
| 3a | `scripts/deploy-when-quiescent.sh --fire`. After the deploy: `systemctl is-active llama-vlm-cap.service` answers `inactive` within 2 h of the last request; `systemctl --user show fleet-review.service -p Environment` lists both variables; start `fleet-review.service` once by hand and read `~/.local/state/site-monitor/fleet-review.log`. |
| 4b | Capture hook in `scripts/family-redeploy.sh` (vision-review-agent). |
| 5b | One upstream entry for the vision backend in `modules/nixos/services/ai-meter.nix`, a client key for the reviewer, `baseUrl` on the proxy (`ports.ai-meter`) with the path `/v1/llama-vlm`; one probe call through the proxy before the first pass. |
