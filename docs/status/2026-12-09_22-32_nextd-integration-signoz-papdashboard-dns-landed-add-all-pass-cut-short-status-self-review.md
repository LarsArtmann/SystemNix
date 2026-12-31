# Status 2026-12-09 22:32 — nextd integrated into SigNoz + PapDashboard + DNS (committed, eval-verified); the "add it all" pass was cut short by the report order mid-dashboard-study; deploy blocked twice over (foreign parca assertion, then rc=102 tree churn)

**Session:** nextd three-surface integration, owner-ordered ("Is nextd integrated into SigNoz, PapDashboard, and the local DNS system? If not make it! GO!"), then "add it all", then "write the report".
**Lint suite:** statix / deadnix / gatus-config-parse ran 22:32-22:41 — ALL GREEN (gatus validated 343 endpoints incl. my 3; statix warnings only in foreign files).
**Tree state at authoring:** HEAD `dda56c0ef` (auto-commit daemon heuristic sweep), all nine session files verified `git cat-file -e HEAD:<path>` present. Working tree additionally carries two sibling sessions' in-flight work (NOT mine, untouched): `modules/nixos/services/parca.nix` + parca research/status docs, and a nixpkgs float mid-build (their 19:10 status report).

---

## The answer the session opened with

**No on all three surfaces.** Repo-wide `grep nextd` over `*.nix` had zero hits; nextd was a fully hand-placed user daemon (units + binary, `docs/hand-placed-units.md`), integrated into nothing. It became integrable today because upstream `github:LarsArtmann/nextd` shipped a browser UI on 2026-12-09 (`nextd serve` spawns a second loopback TCP listener, default 127.0.0.1:7673, beside the unix socket) — live-verified mid-session: daemon PID 2581810 serving the UI on 7673, binary `313068b2c710` built 17:34Z today.

## What landed (all committed in HEAD)

| File                                        | Content                                                                                                                                                                                                             |
| ------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `modules/nixos/services/nextd.nix` (new)    | `services.nextd-monitor`: 2-min textfile collector unit+timer (`nextd.prom`, 12 metrics, fail-closed), integration registry entry (subdomain `nextd`, Layer 2 protected vHost, 3 Gatus checks, tile), catalog entry |
| `platforms/common/dns-local.nix`            | `"nextd"` local subdomain                                                                                                                                                                                           |
| `lib/ports.nix`                             | `nextd-ui = 7673`                                                                                                                                                                                                   |
| `modules/nixos/services/_signoz-alerts.nix` | 2 or-absent rules: "nextd Service Down" (critical), "nextd Queue Stale (>45m)" (warning)                                                                                                                            |
| `platforms/nixos/system/configuration.nix`  | `services.nextd-monitor.enable = true`                                                                                                                                                                              |
| `docs/services/nextd.md` (new)              | runbook: scope, metrics table, emission-order contract, alerts map, operating, eval-verification commands                                                                                                           |
| `docs/agents/integration-registry.md`       | regenerated service-matrix block (+ `nextd` row, + sibling rows parca/pim-sync/system-health — the matrix is tree-truth)                                                                                            |
| `README.md`, `FEATURES.md`                  | doc-count re-stamps: 164 modules / 343 endpoints / 78 mkRule sites                                                                                                                                                  |

## a) FULLY DONE

1. **Registry entry** — `services.integration.nextd` (subdomain `nextd`, port `nextd-ui`, `vHost.layer = "protected"`, unit `nextd.service`). Evidence: `nix eval --raw .#nixosConfigurations.evo-x2.config.services.integration.nextd.subdomain` → `nextd`.
2. **DNS** — `"nextd"` in `platforms/common/dns-local.nix`; the eval-time subdomain assertion (subdomain must be in dns-local) passed inside the toplevel eval.
3. **Caddy vHost** — `services.caddy.virtualHosts."nextd.home.lan".hostName` renders; Layer 2 = oauth2-proxy forward-auth externally, LAN bypass.
4. **PapDashboard tile** — present in the `extraTiles` LIST (it is a list, not an attrset — my first probe missed that): `{"name":"nextd","group":"Development","href":"https://nextd.home.lan","icon":"git.png","description":"Dispatch queue — ranked GitHub work, external-humans-first"}`; `git.png` confirmed present in the pinned dashboard-icons pack (store listing).
5. **Gatus checks ×3** — "nextd UI" (`/healthz`, 1m, status+`"ok":true` body), "nextd Service Health" (textfile, 2m: `nextd_daemon_up 1` / `nextd_ui_up 1` / `nextd_scrape_errors 0`, two-leg anchored pats), "nextd Queue Freshness" (textfile, 2m: `nextd_queue_stale 0` + scrape errors). All three render in `services.gatus.settings.endpoints`. Every checked line follows the not-last emission contract (gatus TrimSpaces `[BODY]`).
6. **SigNoz ingestion path** — `nextd-metrics.service` + `.timer` (OnBootSec 90s, OnUnitActiveSec 2min) write `nextd.prom` into the node_exporter textfile dir; series reach SigNoz via the existing `signoz-node-exporter` :9400 scrape. `mkRule` ×2 with the or-absent convention; both validated by `validateTarget` during the toplevel eval.
7. **Collector logic proven live** — prototype run against the REAL daemon three times: success file (12 metrics, `daemon_up 1`, `ui_up 1`, age 898s, stale 0), fail path (binary missing → fail-closed two-line file), daemon-down path (file-direct queue facts still read, `daemon_up 0` with `scrape_errors 0` — the honest split). GNU `date` parses nextd's nanosecond ISO timestamps (verified first).
8. **Collector derivation built** — `nix-store --realise` of the writeShellApplication output succeeded; shellcheck (NixOS optional checks) green.
9. **Catalog entry** — `services.catalog.nextd` = `{subdomain, port 7673, healthPath "/healthz", owner "lars", description}` (eval JSON read back).
10. **Eval gates** — the full toplevel eval reached the assertion stage with EXACTLY ONE failure, the foreign parca 8116 gatus-coverage assertion (sibling session's module, not mine) — every assertion touching my surfaces (tile coverage, subdomain, port audit, systemd shapes, memory-watermark, deploy-restart) passed.
11. **Doc-count + matrix gates** — `checks.doc-counts` and `checks.registry-matrix-drift` both built green after the re-stamps/splice.
12. **Runbook** — `docs/services/nextd.md` (integration-registry step-13 surface reconciliation done for every surface the module touches).
13. **Runbook routing compliance** — the three mandated runbooks were read BEFORE touching service modules: `docs/agents/integration-registry.md`, `docs/agents/monitoring.md`, `docs/agents/sso-dns.md`.

## b) PARTIALLY DONE

1. **The "add it all" pass** — cut short by the report order ~20 minutes in. Done in that pass: fresh toplevel eval attempt (died rc=102 tree-churn, see §d.8), dashboard-authoring study (ai-meter.json structure read: v6 schema, `systemnix-<slug>` name, owner tag, `spec.panels` keyed `<uuid5>-<name>`, layouts `$ref` items, `duration`/`refreshInterval`/`links` keys present). NOT landed: the `nextd.json` dashboard file itself, the collector's env-overridable defaults, the by_class gauges, the runbook additions, the queue-row updates, the hand-placed-units cross-link. Zero new files from this pass; tree unchanged since HEAD `dda56c0ef`.
2. **Deploy** — NOT done, blocked twice over: (i) the first toplevel eval failed on the foreign parca 8116 assertion (their unprobed port, their wave); (ii) the second attempt died rc=102 `contents have changed` mid-eval — a sibling session was editing the tree during the 5-minute eval (the documented parallel-session eval-fuse class). A deploy needs a quiescent tree AND the parca gate resolved.
3. **Lint suite** — RESOLVED at 22:4x: statix / deadnix / gatus-config-parse all green (details in §d.6 addendum).
4. **The status report itself** — this document; §f harvest deliberately deferred (see the harvest-decision section).

## c) NOT STARTED

1. Post-deploy verification battery, end to end (DNS resolve, vHost TLS + forward-auth, UI render, UI mutation CSRF round-trip, timer/first `.prom`, node_exporter serving, Gatus first-green, SigNoz series + rules + route policies + journald service name, tile dot, manifest entry).
2. The SigNoz dashboard (`modules/nixos/services/dashboards/nextd.json`) — 11-panel layout sketched (guide text tile, 4 stat tiles, queue-items + queue-age time series, suppressed/evicted/scans-failing trio, up-signals stepped panel), zero bytes written.
3. by_class (bot/owner) gauge emission.
4. A consumer for `nextd_scans_failing` (currently info-only, unchecked by any Gatus/SigNoz branch — threshold semantics need an owner call: per-repo `ok=false` can be transient rate-limiting).
5. `docs/hand-placed-units.md` nextd entry → runbook cross-link.
6. TODO queue hygiene: the `[ready]` row "Declare nextd as a SystemNix-managed user service" (TODO_LIST + `docs/todo/services.md`) still says "ZERO flake references" — now half-stale: the units/binary remain unreferenced, but the collector now depends on the hand-placed binary path (`nextdBin` option), an extra coupling the takeover would remove. Both queue surfaces need the nuance (queue↔library drift rule).
7. Upstream nextd repo items (NOT this repo): the permanent drift-warning false positive (12-char vs 40-char comparison in `staleBinaryWarning`, open since 11-29), the /refresh-500 + watchdog-hang class, the vanished-binary deleter watch row.
8. rpi3-dns failover-peer behavior for `nextd.home.lan` during evo-x2 downtime (the Pi serves the same zones; the name will resolve but nothing answers behind it — expected, undocumented).
9. Service-takeover row execution itself (the pre-existing `[ready]` queue item — untouched this session, as scoped).

## d) TOTALLY FUCKED UP (mine, brutally honest)

1. **~15 minutes of fleet-wide eval outage.** I wrote `modules/nixos/services/nextd.nix` WITHOUT the auto-discovery wrapper shape (`_: { flake.nixosModules.<name> = {inner}; }`). The file is imported into the FLAKE-PARTS module tree (`flake.nix` `imports ++ discoveredModulePaths`), so my top-level `config` keys were merged as flake-parts definitions — `systemd` undeclared → EVERY flake-level eval broke for every session, including `nix fmt`. This is precisely the documented "an eval-FORCED file is a fleet-wide fuse" class, and I violated its discipline: no throwaway worktree, no same-batch parse, no cheap flake-level force after creation. I had even READ miniflux's wrapper header during research and still wrote the wrong shape.
2. **Two rounds of misdiagnosis before the real cause.** Error one ("services.catalog does not exist") I read as the documented mkIf-wrapped-empty trap and restructured my guards (bank-sync shape — harmless, but not the fix). Error two ("attribute pkgs missing") I chased as a module-args problem. Only the `--show-trace` frame ("definitions for \`systemd' ... from nextd.nix") named it. Cost: ~6 eval cycles, each 1-5 minutes on a loaded box, plus two syntax slips (brace-counting) during the restructure.
3. **A parse error one batch late.** The `case "$1" in '' |` line — a bare `''` inside a Nix indented string — died at `nix-instantiate --parse` in the batch AFTER the write (the rule demands the parse in the SAME batch as the edit). Caught cheap, but the discipline was still violated.
4. **The shipped collector is less testable than my prototype.** The prototype had `NEXTD_TEXTFILE_DIR`-style env overrides; the shipped writeShellApplication bakes every value, so the exact deployed artifact has never been executed — only a logic-identical prototype ran. A testability regression I introduced in the "final" version.
5. **Doc-count stamps I inherited were wrong and I absorbed the debt silently into my re-stamp.** The tree was at 162 modules / 336 endpoints / 76 mkRule sites in the docs but eval truth was 164 / 343 / 78 — the deltas were sibling sessions' unstamped waves. My stamps carry them as "+N unstamped, counted honestly (the 2026-11-09 precedent)" — honest but unattributed; the fleet's stamp-hygiene loop (doc-counts catch) keeps absorbing this and it is worth an owner look at the underlying cause (sessions landing eval-relevant changes without re-stamping).
6. **The pre-commit lint legs never ran on my files.** The daemon commits `--no-verify`, so statix / deadnix / gatus-config-parse skipped everything I touched; I noticed only at close-out. Remediation launched at 22:32 (job 04B), result below.
7. **Wrong Pareto order under the "add it all" interrupt.** I started the biggest, most speculative item (dashboard authoring) before the cheap mechanical ones (runbook additions, queue-row updates, collector tweaks) — the interrupt then cut the pass before ANY of it landed, so the ordering bought nothing.
8. **Probe attr-path misses (small, wasteful):** assumed `extraTiles` was name-keyed (it is a list); `--raw` on an empty `serverAliases` list errors (probe artifact, not a config fault).
9. **No lies found on re-read:** every green claim in the close-out maps to a quoted command output; the one soft spot — "collector built (shellcheck green)" — is true of the derivation but the deployed artifact never executed (§d.4); the close-out did say the integrations were tree-state, not live state.

**Lint suite (patched 22:4x):** all three legs GREEN, run at 22:32-22:41 (job 04B) — `deadnix` clean, `gatus-config-parse` OK: **"gatus validated the rendered config: Validated 343 endpoints"** (the real gatus binary accepted my 3 new checks' alert strings + pat conditions at startup-validation level), `statix` rc=0 with warnings only in FOREIGN files (`parca.nix` — the sibling session's in-flight module — plus `test-infra-health.nix` and `llama-chat.nix`, all pre-existing, non-fatal). Nothing in my nine files. This closes the daemon-bypassed-hooks gap for this session's surface.

## e) WHAT WE SHOULD IMPROVE

1. **New auto-discovered module = copy an existing module's wrapper verbatim as the scaffold**, then fill in. The wrapper shape is a lint-checked contract (`lint-static.nix` shape check); nothing about it is optional.
2. **Same-batch verification for new `.nix` files, one step further than parse:** after `nix-instantiate --parse`, also force the flake-level surface cheaply — `nix eval .#nixosModules.<name> --apply '_: 1'`-style force would have caught the unwrapped wrapper in seconds instead of 30 minutes of fleet-wide breakage. Parse alone cannot catch shape errors (the file parsed fine).
3. **Keep testability hooks in shipped scripts.** Env-overridable defaults (`${VAR:-baked}`) cost nothing and let the exact deployed artifact be executed in a sandbox. I had them and removed them.
4. **Author the post-deploy verification checklist at implementation time**, not after. Every new surface should land with its own battery (the repo's §-numbered pre/post-deploy culture exists precisely for this).
5. **Read the routing-table row for every domain actually touched.** I read the three service-facing runbooks but skipped `docs/agents/systemd.md` while adding systemd units (shapes were copied from proven modules and the shape audits passed — process miss, not a defect miss).
6. **Run the repo's own lint suite before declaring done** whenever the daemon bypassed hooks on your files: `nix build .#checks.x86_64-linux.{statix,deadnix,gatus-config-parse} --no-link`.
7. **Probe option shapes before eval-guessing** (list vs attrset) — one `jq 'keys'` on an eval dump beats two dead evals.
8. **Re-derive inherited stamps before editing docs** (I did evaluate first here — keep it mandatory).
9. **Under an interrupt, do the cheap complete things first**; the speculative ones survive a cut.

## f) Up to 50 things to get done next

**Deploy + live verification (the wave is tree-complete, zero of this has run):**

1. Resolve the foreign parca 8116 gatus-coverage gate (owning session: add the endpoint or `allowPorts`) — prerequisite for any clean toplevel eval.
2. Obtain a quiescent-window clean toplevel eval (two attempts so far: foreign assertion; rc=102 churn).
3. Fire the deploy (`bash scripts/deploy-when-quiescent.sh --fire` is the patient path on this box).
4. Deploy anchor discipline: `readlink /run/current-system` == newest `system-N-link`; boot-entry anchored (`✓ Boot-entry anchored` in the deploy log); `nix run .#pre-reboot-check` if a reboot follows.
5. `getent hosts nextd.home.lan` — DNS record live on dnsblockd.
6. Loopback vHost probe: raw HTTPS GET `https://nextd.home.lan/healthz` via the openssl s_client recipe (LAN IP, not loopback) → expect the UI JSON `{"ok":true,"service":"nextd-ui"}`.
7. External forward-auth round-trip (oauth2-proxy → Pocket ID) from a non-LAN vantage — owner or headless.
8. Headless-Helium render capture of the UI through the vHost (DevTools recipe) — pages render, queue rows visible.
9. UI mutation CSRF posture through the vHost: a token-less POST to a mutation route must refuse; one authenticated claim/done round-trip on a scratch item proves the origin wiring (mutations are REAL — eyeball the key before `done`, per the next-queue skill).
10. `nextd-metrics.timer` active; first `nextd.prom` written; line-count readback.
11. node_exporter serves the 12 `nextd_*` series (python-urllib gunzip recipe on :9400/metrics) with `node_textfile_scrape_error 0`.
12. The §10 phantom-metrics WARN-loan clears at the deploy after next (metrics now exist at validation time).
13. Three Gatus checks first-green — read ONE check's verdict from gatus.db (`endpoint_uptimes` join, the 12-08 recipe), never from the 401-gated API.
14. SigNoz series fresh: `scripts/metric-exists.sh nextd_daemon_up` (+ siblings) against samples_v4.
15. SigNoz rules provisioned: `GET /api/v3/rules` match by `alert` string; two ruleId-named route policies exist; `disabled=false`.
16. SigNoz journald: `logs_v2` `service.name` = `nextd` flowing (post-cutover name form).
17. PapDashboard tile dot live (page capture; the dot rides the Gatus probe).
18. `/etc/systemnix/integration-manifest.json` of the new generation carries `services.nextd`.

**SigNoz dashboard (the interrupted item):**
19. Author `modules/nixos/services/dashboards/nextd.json` — 11-panel sketch: reading-guide Text tile (w12 h5); stat tiles Daemon Up / UI Up / Queue Items / Queue Stale (w3 h4 ×4, rows span 12); Queue Items (24h) + Queue Age (s, threshold 2700) time series (w6 h6 ×2, spanGaps fillOnlyBelow 15m); Suppressed / Evicted / Scans Failing (w4 h5 ×3); Up Signals stepped lines (w12 h4, one query `{__name__=~"nextd_(daemon|ui)_up"}`); `systemnix-nextd` slug, owner=systemnix tag, duration/refreshInterval/links keys, deterministic uuid5-style panel IDs, titles ≤17 chars, unit ids from `lib/signoz-unit-ids.txt` (`bool`, `locale`, `s`), no variables.
20. `checks.signoz-query-lint` green on the file (and its selftest untouched).
21. Dryrun first: POST as `systemnix-nextd-dryrun` ("delete me"), headless render capture, fix cut titles/clipped text, delete the copy.
22. PUT to the live slug (dashboard exists immediately; the deploy-time provisioner then converges skip-clean).
23. Post-deploy: panels populate; run the threshold-tile color audit (share of red/green per tile, the 12-27/28 recipe).
24. by_class panels only after the collector emits the gauges (item 27).

**nextd-module remainder ("add it all" items not yet landed):**
25. Collector: restore env-overridable defaults (`${NEXTD_TEXTFILE_DIR:-<baked>}` family) — testability of the exact shipped artifact.
26. Collector: emit by_class gauges (`nextd_queue_items_bot` / `_owner`, or a labeled `nextd_by_class{class=...}`).
27. Execute the shipped script itself (with sandbox overrides) — retire the "prototype ran, artifact never did" gap.
28. Runbook: add the post-deploy verification checklist (items 5-18 as a §).
29. Runbook: one-line decisions that are currently only in my head — no backup registry entry (state re-derivable), `monitored = false` (user unit; system-health probes system units), `scans_failing` info-only until a consumer asks, no SSE proxy through the vHost (the UI does not need `/events`; don't "fix" it later).
30. `docs/hand-placed-units.md`: nextd entry cross-link → `docs/services/nextd.md`.
31. TODO_LIST.md + `docs/todo/services.md`: update the takeover row's premise (units/binary still unreferenced; the collector's `nextdBin` path dependency is new coupling the takeover removes) — edit BOTH surfaces in one pass.
32. Runbook: clock-skew note for `nextd_queue_age_seconds` (clamped at 0) + `queueStaleSeconds` is the single threshold owner (Gatus pat + SigNoz rule read the pre-computed flag).
33. Consider `nextd_queue_stale` threshold source-of-truth drift: collector option vs the SigNoz rule description text ("45 minutes") — keep the description in sync if the option ever moves.

**Upstream nextd repo (not SystemNix — flagged, owner's call):**
34. Fix the permanent drift-warning false positive (`staleBinaryWarning` compares 12-char vs 40-char; open since 2026-11-29, journaled noise every tick).
35. The /refresh-500 + watchdog-hang class watch rows (`docs/todo/services.md`) — fixes live upstream; keep the SystemNix watch rows until a verified 200 tick.
36. The vanished-binary deleter watch row (`services.md` ~line 1274) — still open, still unexplained.
37. Upstream `nextd watch` liveness probe budget note to go-daemon (open upstream item from the 11-29 report §f.30).

**Fleet/process hygiene observed this session:**
38. The doc-counts stamp-debt loop: sessions keep landing eval-relevant changes unstamped and the next re-stamp absorbs them ("counted honestly") — worth a mechanical fix (a doc-counts pre-commit catch keyed on module/gatus/rule file changes), rather than a third absorb.
39. `checks.registry-matrix-drift` regenerated table now carries sibling rows (parca, pim-sync 1→2, system-health 43→44) — their owners should know their changes rode my splice; the matrix is tree-truth by design.
40. The rpi3-dns peer: verify + document `nextd.home.lan` behavior during evo-x2 downtime (name resolves from the Pi's zones, nothing answers — expected, but undocumented).
41. CI can't run any of these gates (`nix-check.yml` red on private-input auth, owner PAT step) — the eval truth this session is host-local only; the T02 owner step unblocks the whole layer.
42. gatus-config-parse (running now) is the only layer that sees descriptions composed across registry modules — keep running it by hand whenever daemon sweeps bypass hooks (rule 6 in §e).
43. Consider a fleet-level "new module file" guard: a pre-commit (or hook) check that a NEW auto-discovered `.nix` parses AND its `flake.nixosModules.<name>` attribute forces — mechanical prevention of §d.1 for the next session.
44. The collector's failure-path alert wording: Gatus alerts say "daemon down" for scrape_errors too — consider a distinct "collector" alert split at the next wording pass (low priority; absence legs already fail-closed).
45. `nextd_queue_closed_in_window` / `nextd_ledger_records` are emitted but unconsumed — same class as scans_failing; note in the runbook's metric table which metrics are info-only (the table exists; the consumer column is implicit — make it explicit).
46. Step-13 surface reconciliation for nextd is green today (catalog/integration/matrix/gatus/runbook agree) — re-run it after items 25-31 land.
47. FEATURES.md file/helper census line ("171 files total, 9 helpers") was left untouched — informational, now stale by this session's +1 file +2 docs; re-derive on the next docs pass.
48. The two lint-suite results (statix/deadnix/gatus-config-parse) — if any leg finds anything in my module, fix forward and re-stamp this report's §d.6.
49. Re-deploy note: `deploy.sh` restarts the SigNoz provisioner at switch — watch its journal for "Unchanged: skipping" per dashboard/rule once, proving convergence against the files.
50. Queue harvest of this report's §f: see the harvest decision below — deliberately deferred to your next instruction.

**Harvest decision (doctrine-required record):** NONE of §f is harvested into `TODO_LIST.md` / domain libraries at authoring time. Reason, recorded in place of the harvest: the owner's sequencing this hour was "add it all" (execution) then "write the report" (this document) with an explicit THEN-WAIT — the §f list is the execution menu for the next instruction, and minting up to 50 queue rows would violate the intake cap (≤3 new rows a session, close-as-you-mint) for zero immediate value. Items 30/31 (queue-row premise updates) are the only ones I consider pre-authorized by "add it all" and they are queued in §b/§c as part of the interrupted pass, not as new rows.

## g) Three questions I cannot answer myself

1. **Deploy authority tonight:** the deploy is double-blocked — the sibling session's parca 8116 assertion (theirs to fix) and their still-active nixpkgs float mid-build (rc=102 churn evidence at 21:5x). Do you want me to wait for their tree to settle and fire `deploy-when-quiescent --fire` myself with the nextd wave, or do you gate tonight's deploys?
2. **nextd mutation surface:** the UI can claim/done/defer FLEET work items, and Layer 2 `protected` leaves LAN access open (no login from inside the house; external rides oauth2-proxy). Keep LAN-open, or flip `nextd.home.lan` to unconditional forward-auth (Layer 2+, no LAN bypass)? Gatus/collector/tile probes are loopback-direct and unaffected either way — this is purely a household trust-policy call.
3. **Dashboard yes/no:** I was mid-authoring the 11-panel `nextd.json` when you ordered the report. Finish it and provision (live via API now, converging at deploy), or do the two Discord-paging rules + three Gatus checks already cover what you want to see?

## Sibling sessions observed (flagged, NOT touched)

- `modules/nixos/services/parca.nix` modified; parca research doc + 18:34 and 19:10 status reports; their parca module currently fails the fleet's gatus-coverage assertion (port 8116 registered by a live unit, never probed) — that assertion was the ONLY failure in my first toplevel eval.
- A nixpkgs float mid-build (their 19:10 report); my second toplevel eval died rc=102 `contents have changed` under their churn.
- Both waves rode into the regenerated service matrix and my doc-count re-stamps as honest unattributed deltas.

## Open, not touched

1. The pre-existing nextd watch/ready rows (`docs/todo/services.md` 796, 1274, 1309 + `TODO_LIST.md` 496) — premises untouched, item 31 pending.
2. The nextd repo's own open items (§f 34-37).
3. CI layer redness (`nix-check.yml` et al.) — owner PAT step, §f 41.
