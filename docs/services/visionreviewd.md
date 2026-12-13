# visionreviewd (vision review agent)

**Service:** `services.vision-review-agent` — `modules/nixos/services/visionreviewd.nix`, a thin SystemNix wrapper around the upstream `vision-review-agent` nixosModule (the input owns every option incl. `llamaServer.{enable,package,model,port}`). SystemNix layers only: the flake-input package, registered llama port, onFailure alert routing, and the registry entry.

**No HTTP surface by design** — the daemon writes markdown reviews and talks to its llama-vlm model over loopback. The registry entry is monitored-only: NO vHost, NO Gatus check — probing the socket-activated llama-vlm endpoint would defeat its idle-unload TTL by keeping the model permanently resident (the fastflowlm doctrine: never probe what socket-activation is supposed to unload).

## Model

- **`llama-vlm-e4b` (`gemma-4-e4b-uncensored`, `127.0.0.1:8127`) since 2026-12-13.** The second server, `cap` (`nsfwcaption-qwen3-vl-8b-v3`, 9.9 GB, ports 8128 and 8138), was removed. Its readers were this daemon, which has found nothing to review since 2026-12-03 (first trap below), and the user-level monthly `fleet-review`. What did reach it was the health hub's drift sweep, which runs 15 minutes after every boot: on 2026-12-12 it cold-loaded both vision servers (18 GB, 15 and 16 minutes each on the saturated root disk). That sweep no longer connects to ports of socket units ([health-dashboard.md](./health-dashboard.md)). The weights stay on disk under `/data/ai/cache/huggingface/hub/`, because generations before this one still name them.
- **Wired, not exercised.** No review has been requested with this model: the daemon finds no screenshots (first trap below). E4B answers a vision request only with room above its thinking: on the iGPU build `max_tokens` 80 returns empty content and 3000 returns the description in 14.4 s ([llama-rag.md](./llama-rag.md)). The daemon leaves that room open: it builds its model agents without an output limit, so the request carries no `max_tokens` (`internal/reviewd/reviewer.go`, `newAgent`), and its request timeout is 12 minutes. Its review quality with this model is unmeasured; the options matrix in `docs/planning/2026-12-11_06-24_vision-review-options-matrix-daemon-access-reviewer-model-deploy-capture-trigger-owner-ruling-open.md` lists it as candidate 2b, and the daemon's access and reviewer decisions are still the owner's.
- **The user-level copy is not managed here.** The monthly `fleet-review` (home manager, `platforms/nixos/users/home.nix`) runs the same binary against `~/.config/visionreviewd/websites.json`, a runtime copy of the upstream activation template. Re-point that file by hand whenever the model changes; unlike the system config it has no `healthGate` stanza, so each of its passes opens the model socket before it reviews anything.

## Ops

- **Monitoring = unit state only** — system-health `monitoredServices` + onFailure (Discord); a silent wedge is covered by the unit's own restart behavior, not endpoint probes.
- **The llama leg is socket-activated** — first review after idle pays the cold load; that is expected latency, not an incident.
- **Upstream moves fast** — this wrapper dropped its old lazy `or null` guard once the input shipped the module (2026-09-22); option surface changes land upstream, this file only tracks the four layered concerns.

## Related

- [fastflowlm.md](./fastflowlm.md) — the socket-activation + never-probe doctrine
- [llama-rag.md](./llama-rag.md) — the other llama-server fleet members

## Traps

- **The daemon sees no views and has never written a review:** since activation it has logged 1060 review passes with `views=0` (since 2026-12-03); it runs as `DynamicUser` (uid 62003, no supplementary groups) and `/home/lars` is mode `0700`, so its configured screenshot globs under `/home/lars/.local/share/vision-review-agent/screenshots/` match nothing it can reach (128 PNGs exist). Fix direction: bind the screenshots directory read-only into the unit, or run the daemon in the user layer. [the 2026-12-11 report](../status/2026-12-11_00-42_visionreviewd-reviews-nothing-dynamicuser-cannot-traverse-home-fleet-review-aborts-caption-model-pinned-by-health-probe-nsfwcaption-dated-better-models-on-disk-untested-status-self-review.md)
- **Its reviews would be unreadable:** the daemon writes its reviews under `/var/lib/visionreviewd` (reached through `/var/lib/private`, mode `0700 root`), which user `lars` and agent sessions cannot read. [the 2026-12-11 report](../status/2026-12-11_00-42_visionreviewd-reviews-nothing-dynamicuser-cannot-traverse-home-fleet-review-aborts-caption-model-pinned-by-health-probe-nsfwcaption-dated-better-models-on-disk-untested-status-self-review.md)
- **Its health probe kept the caption model resident:** the probe (`GET /v1/models` on `127.0.0.1:8128`) ran every 10 minutes, and each probe counted as activity for the llama-vlm idle check, so `llama-vlm-cap` stayed resident with zero inference requests (2026-12-07 21:51 to 2026-12-11). [the 2026-12-11 report](../status/2026-12-11_00-42_visionreviewd-reviews-nothing-dynamicuser-cannot-traverse-home-fleet-review-aborts-caption-model-pinned-by-health-probe-nsfwcaption-dated-better-models-on-disk-untested-status-self-review.md) Switched off on 2026-12-11 (`healthGate.enabled = false` in `platforms/nixos/system/configuration.nix`) and live on generation 1044 (2026-12-13): the rendered `/etc/visionreviewd/config.json` carries it, and the boot of 2026-12-12 22:03 shows no bridge instance after the sweep's. A first review now pays the cold load of its model.
