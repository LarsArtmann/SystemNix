# visionreviewd (vision review agent)

**Service:** `services.vision-review-agent` — `modules/nixos/services/visionreviewd.nix`, a thin SystemNix wrapper around the upstream `vision-review-agent` nixosModule (the input owns every option incl. `llamaServer.{enable,package,model,port}`). SystemNix layers only: the flake-input package, registered llama port, onFailure alert routing, and the registry entry.

**No HTTP surface by design** — the daemon writes markdown reviews and talks to the llama-vlm captioner over loopback. The registry entry is monitored-only: NO vHost, NO Gatus check — probing the socket-activated llama-vlm endpoint would defeat its idle-unload TTL by keeping the model permanently resident (the fastflowlm doctrine: never probe what socket-activation is supposed to unload).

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
- **Its health probe keeps the caption model resident:** the probe (`GET /v1/models` on `127.0.0.1:8128`) runs every 10 minutes, and each probe counts as activity for the llama-vlm idle check, so `llama-vlm-cap` stays resident with zero inference requests (2026-12-07 21:51 to 2026-12-11). [the 2026-12-11 report](../status/2026-12-11_00-42_visionreviewd-reviews-nothing-dynamicuser-cannot-traverse-home-fleet-review-aborts-caption-model-pinned-by-health-probe-nsfwcaption-dated-better-models-on-disk-untested-status-self-review.md) Switched off in the tree on 2026-12-11 (`healthGate.enabled = false` in `platforms/nixos/system/configuration.nix`): live until the next deploy, after which the backend idles out two hours after its last request.
