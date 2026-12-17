# HA GPS zones from sops end-to-end + two float breakages repaired mid-flight (full status self-review)

**Scope.** One user ask ("add the Gym/Reception/Packages/Groceries zone I made in Home Assistant to nix, encrypted") turned into three deliveries: the encrypted zones feature, and the repair of two independent lock-float breakages that had left every evo-x2 toplevel eval dead (which also blocked this task's own verification and any deploy). Written 2026-12-17 18:25 CET; session ran roughly 15:55 to 18:25; the work is spread over at least three other sessions' commits (Caddy autopsy, broadwell runner, Xiaomi sensor) that shared the tree and the daemon batches.

**State at writing.** HEAD `49919ea92` and moving (daemon batches every few minutes, several parallel sessions). Every load-bearing piece of this session is verified present at HEAD by `git grep` at HEAD (zonesScript ×4, `home_assistant_zones` in sops.nix + the encrypted file, `zones.enable`, `zone-in-yaml` leg, `home-assistant-zones-selftest`, the zone-block assertion). Nothing of mine is left uncommitted.

## a) FULLY DONE

1. **Live zone read.** sudo worked in this session; read `/var/lib/hass/.storage/zone`. Exactly ONE zone exists, literally named "Gym, Reception, Packages, or Groceries" (id `gym_reception_packages_or_groceries`, radius 15.0, icon `mdi:dumbbell`, passive false, with coordinates). The "or" is part of the name the owner typed in the UI.
2. **Storage schema verified from the deployed package** (homeassistant 2026.12.1 source in the store, not from memory): `.storage/zone` is `{"version": 1, "minor_version": 1, "key": "zone", "data": {"items": [...]}}`, items carry `id` + name/latitude/longitude/radius/icon/passive (ZoneStorageCollection over DictStorageCollection, STORAGE_VERSION 1).
3. **The sops secret.** `home_assistant_zones` added to `platforms/nixos/secrets/home-assistant.yaml`, value = the live zone as a JSON array held in one string. Written with `sops set --value-file` from files (coordinates never on a command line, never in the transcript), verified by `sops -d --extract` + shape check that prints name/radius only, file still `600 lars:users`, `scripts/sops-value-types.sh` green (93 declared keyed secrets, 0 non-strings).
4. **`sops.nix` declaration** guarded by `svcEnabled "home-assistant" && config.services.home-assistant.zones.enable`, owner/group `hass`.
5. **`zonesScript`** (`home-assistant-zones.py` in the module): validates each zone (slug id `[a-z0-9_]+`, non-empty name, lat/lon ranges and finiteness, radius ≥ 0 coerced float, icon/passive types), merges by id into `.storage/zone` (declared zone added or replaced in place; a UI-made zone Nix does not declare STAYS; nothing is ever removed), writes atomically with 0600 only when something changed, and every tolerance path leaves the store untouched (missing/PLACEHOLDER/non-JSON secret → `zones not set`, rc 0; corrupt store → rc 1 `nothing was changed`). Nothing prints coordinates.
6. **Module wiring:** `services.home-assistant.zones.enable` (mkEnableOption), internal readOnly `zonesScript` option (selftests consume it), preStart line guarded by `cfg.zones.enable` beside the location script, and an eval assertion: `services.home-assistant.config` must not carry a `zone` block (public repo, configuration.yaml is world-readable in the store).
7. **evo-x2 enable:** `zones.enable = true;` in `platforms/nixos/system/configuration.nix` beside `location.enable`.
8. **Selftest** `home-assistant-zones-selftest` (flake/parts/checks/selftests.nix): fresh store, merge that keeps a UI-made "Cafe" zone and updates the declared gym in place, idempotent second run (mtime unchanged), placeholder secret, out-of-range latitude, non-JSON secret, corrupt store (rc 1). Built green in 51 s and evaluated green again inside the 21-minute pre-commit walk.
9. **Negative leg** `homeassistant zone-in-yaml` in scripts/negative-test-lints.sh, pinned to the assertion's report line.
10. **Assertion PROVEN by a control + mutation toplevel eval pair** (the eval_case contract, run by hand on rsync copies): pristine copy rc 0; `zone = [{ name = "Gym"; ... }]` mutation rc 1 with the marker `must not carry a zone block`. This is the same proof the nightly group run would give for this leg.
11. **Formatter proofs:** `nix fmt -- <5 files> --fail-on-change` → 0 changed; DOMAIN_LANGUAGE.md via `dprint fmt` with a python word-multiset proof (identical word streams; the only counter differences are the separator-row dash runs the realignment changes).
12. **Fleet repair A — go-hotspot.** The floated tip `199961a` had dropped `self` from its flake outputs signature (`outputs = { nixpkgs, flake-utils }:`), so EVERY evaluation of the input failed ("function 'outputs' called with unexpected argument 'self'") and any host eval touching `larsPackages` died. Fixed in the go-hotspot repo (`ce830ab`, "fix: restore self argument to flake outputs so the flake evaluates"), PUSHED (the owner pin doctrine: fix upstream, never pin the input), and re-floated here (`nix flake update go-hotspot` → `ce830ab`).
13. **Fleet repair B — go-licenses overlay.** `overlays/shared.nix` passed `go` to `go-licenses.override`, an argument the floated nixpkgs package no longer accepts ("anonymous lambda called with unexpected argument 'go'", also fatal for every toplevel eval). The block's own comment sets the drop condition ("Drop the whole block once nixpkgs' default go >= 1.27") and the locked nixpkgs ships `go = go_1_27`, so the whole block was dropped per its own doctrine.
14. **go-licenses runtime probe:** rebuilt v2.0.1 with the full overlay stack (`nix build` of `pkgs.go-licenses` through `overlays/sharedOverlays` + the locked NUR) and executed against a real module (go-hotspot checkout): the binary runs, walks imports and talks to the toolchain. Its csv FATALs on std-package "no module info" errors (upstream v2.0.1 behavior, see §b).
15. **Hygiene:** the three plaintext-coordinate captures were trashed after use; evidence logs live under `~/.cache/ha-zones/` (eval logs, selftest build log, csv outputs).

## b) PARTIALLY DONE

1. **Two of my three commits carry daemon heuristic messages.** `27e753cd7` swept the DOMAIN_LANGUAGE.md commit mid-hook while my daemon-pause marker was held; `0d5759269` (flake.lock + go-hotspot float) and `9b0b97129` (15-file batch incl. overlays/shared.nix) landed as daemon commits. CONTENT is verified in HEAD; the written messages are lost. The marker did not hold twice today.
2. **The pre-commit walk (repo gate) never completed.** It ran 21 minutes, evaluated all five hosts and ~160 checks green INCLUDING every piece of mine, then died on `checks.x86_64-linux.dns-blocker-render`: `labwc-autologin.drv` is not valid — the GC-fixture class already recorded in docs/todo/pipeline.md (2026-12-14, sops.yaml.drv instance). Three fixture rebuilds then lost churn races (rc 102 "contents have changed", the shared tree had parallel sessions committing throughout). A quiescence-gated chain finally got a calm window ("tree clean + cold for 300 s", daemon-pause held) at 18:16:22, got PAST the churn, and the check then ran RED on its own content — dnsblockd render assertions (decrypt-requires-TLS listener, gateway asymmetry) that belong to another session's dnsblockd/Caddy work, not to this task. Until that check is green again at HEAD, every eval-relevant commit's walk dies at the same spot; docs-only commits are unaffected.
3. **The negative-lint homeassistant GROUP was never run** (~15 eval legs, group-only CASES filter, and the whole group was un-runnable until the two breakages were fixed). My single leg is proven by the manual pair above; nightly CI covers the rest.
4. **go-licenses license-row output under v2.0.1 is unverified.** The tool builds and runs, but `csv` on a real module exits 1 on std-import "does not have module info" errors. Whether that differs from the pre-float binary (which the old override rebuilt with go_1_27 + GOROOT) is unresolved — BuildFlow's analyzers are the consumers ("analyzers lead the fleet toolchain" per the dropped block's comment).
5. **The zones feature is not deployed.** In tree, eval-proven, secret in place. The seed is idempotent with the live zone (values derived from the live store), so the next deploy applies nothing visible until the owner changes a coordinate — but the flip to "managed by Nix" happens only at that deploy's activation.

## c) NOT STARTED

1. FEATURES.md / CHANGELOG.md rows for the zones feature (both files are dirty with other sessions' edits right now; I did not touch them).
2. TODO_LIST/docs/todo rows for the pending items below (intake control: closing rows is a precondition for minting; nothing was closed this session, so nothing was minted — the commitments live in commit bodies and this report instead).
3. Correcting the sops SKILL's `sops set --value-file` example, which shows an argument order that does not work (proven today: the flag is a mode switch, the value path stays positional — `sops set --value-file <target.yaml> '["key"]' <valuefile>`).
4. A freshness gate for check eval-time fixtures (the labwc-autologin.drv class) — the existing pipeline.md row covers the mechanism; today added another instance and the churn data below.
5. Any investigation of why the daemon-pause lease did not hold (§g3).

## d) TOTALLY FUCKED UP (own mistakes, with what each cost)

1. **The multiedit misuse.** I fired a 6-edit batch where edits 3 and 4 overlapped: edit 3's anchor matched the location-option block and glued the stray line "the zones alone" onto the location description's tail; edit 4 (the real insertion) then failed because its anchor had changed. Cost: one corrupted option block in the shared tree for one tool round, caught by a targeted grep and repaired with a precise single edit. Root cause: two edits written for the same insertion point, and no uniqueness check of the anchors before firing.
2. **Wrong first diagnosis of the eval breakage.** The trace already said "module argument `larsPackages`", but I patched storbi in the scratch copy's lock first (based on a FETCH_HEAD line in an earlier build log). go-hotspot was the real cause (found later by grepping local checkouts for the broken outputs signature). Cost: one full control+mutation eval round (~2.5 min) plus the patching work, and a wrong sentence in an interim status.
3. **Ignoring the marker-absent signal.** The first mutated-leg eval returned rc 1 WITHOUT the assertion marker — the eval_case contract calls that "caught by EVAL accident" and it was. I proceeded to documentation work before chasing it. Cost: the accident then masked the go-hotspot breakage for another round.
4. **`sops set --value-file` argument order** wrong on the first call (rc 7, "Invalid set index format"). Cost: one failed call; the correct order is now proven and belongs in the skill doc (§c3).
5. **Two lost commit races with a lease that does not hold.** The daemon committed my staged DOMAIN_LANGUAGE.md mid-hook (while `.tq/daemon-pause` existed) and swept the overlay fix later. Content survived both times; messages did not. I also did not verify HEAD identity before/after each hook run, which the fleet rules ask for.
6. **Small shell slips:** `tail -3 file*.log | tail -6` (invalid context flag, output lost) and piping `dprint check` through `tail` so the printed "found 1 not formatted file" carried tail's rc — the exact `producer | grep/tail` trap this repo keeps documenting, tripped twice more.
7. **What I FORGOT until the end:** FEATURES/CHANGELOG rows, the sops-skill correction, TODO rows (deliberate, see §c), and — most materially — I never asked the owner early whether "Gym, Reception, Packages, or Groceries" was ONE zone name or FOUR intended zones; the live store settled it (one zone), but the question was cheap and the user's phrasing was ambiguous.

## e) WHAT WE SHOULD IMPROVE

1. **One edit per anchor.** Near-identical anchors in one file must not share a multiedit batch; verify uniqueness (a grep count) before firing.
2. **Diagnose from the trace before patching.** Enumerate the named module argument's consumers (30 s of grep) before any workaround patch; it would have named go-hotspot immediately.
3. **"rc failed but marker absent" is the headline,** not a detail — the eval_case contract encodes exactly this; treat it as the first thing to chase.
4. **Probe the daemon-pause lease before relying on it** (hold the marker, dirty a scratch file, watch whether a batch lands). Today it failed twice; the fleet convention assumes it holds.
5. **Pre-walk fixture freshness:** a cheap check that every check-referenced drv the walk will demand is valid (the dns-blocker-render/labwc-autologin instance) would have saved the 21-minute walk from its doomed tail. The pipeline.md row is the right home.
6. **Scriptify the manual control+mutation eval pair** (it is the whole eval_case mechanic for one leg) and/or add per-case selection to negative-test-lints.sh — turns a 30-minute group proof into a 4-minute one.
7. **Correct proven-wrong documentation where it lives** (the sops skill) in the same session that disproved it — the skill is in-repo and editable.
8. **Ask the cheap ambiguous-question earlier:** zone count vs zone name cost nothing to ask and an hour of hesitation.

## f) WHAT TO DO NEXT (candidate queue — NOT minted into the todo files; triage needed)

Deploy and live behavior

1. Deploy evo-x2 (`nix run .#deploy`) when the entry gates allow — carries the zones seed, the sops key, and both float repairs into a generation.
2. After that deploy: read `sudo cat /var/lib/hass/.storage/zone` and the unit journal for `GPS zones written` / absence of `zones not set`.
3. Decide zone identity (§g1): keep the single combined zone or split into Gym / Reception / Packages / Groceries with real coordinates.
4. Confirm the phone's companion app sees the zone as expected under the labs feature `zone.improved_presence_detection`.
5. Re-check the configuration.nix comment "Nothing GPS-tracked exists here yet" once a tracker actually exists — it is aging.

go-licenses / toolchain
6. Compare `go-licenses csv` behavior against the pre-float binary (rebuild at the previous nixpkgs rev once, same command) to classify the std-import rc 1 as upstream-vs-regression.
7. Check how BuildFlow invokes go-licenses (flags, tolerance) and whether its license step still passes post-float.
8. If BuildFlow needs the old behavior: re-add a MINIMAL override on the new arg shape (`buildGoModule` only) with a fresh comment — never `go`.
9. Consider an upstream go-licenses issue for the std-import csv FATAL (verify-before-filing first).

Repo gates and the walk
10. Rebuild the GC'd check fixtures (dns-blocker-render / labwc-autologin.drv) and append today's instance to the pipeline.md GC-fixture row.
11. Add the pre-walk fixture-freshness check (§e5) so walks fail in seconds, not after 21 minutes.
12. Investigate the daemon-pause lease (§g3): two failures today, one mid-hook.
13. Scriptify the single-leg control+mutation eval pair (§e6) or add per-case CASES selection.
14. The hook's nix-import-lint leg printed "not on PATH" ERROR and then continued — reconcile with the documented "missing binary refuses" contract.
15. Append today's churn data (3/3 rc 102 on a tree with 5+ minute daemon cadence) to the eval-churn row; consider an eval-cache warm path for the walk.

sops / zones hardening
16. Fix the sops SKILL's `--value-file` example (§c3) and add the proven arg order.
17. Consider a runbook note: zone radius accepts int or float in the secret; the script canonicalizes to float.
18. Optional: a Gatus check or post-deploy leg asserting the zone store's mtime/id set after a deploy (proof-from-bytes for the seed).
19. Optional: extend the config gate to also refuse `zone:` aliases (e.g. `zones`) if Home Assistant ever grows one — currently only `zone` is asserted.
20. Trash-bin hygiene: the trashed plaintext captures still exist in the trash; purge them by full original path (`trash-rm`) if the coordinates should not stay recoverable.

Docs
21. FEATURES.md row: "Home Assistant GPS zones (sops-managed, seeded by id)" under PARTIALLY DONE until the deploy, DONE after.
22. CHANGELOG entry for the zones feature + the two float repairs, if this repo still wants CHANGELOG entries at all (its tail is 2025-07; convention unclear — §g-worthy, folded into question 2 only if space).
23. DOMAIN_LANGUAGE: consider an explicit cross-link row from "Labs preview" to "Presence Zones".
24. Runbook: add the `sops set --value-file` one-liner in the exact proven form to the zones paragraph.
25. Write the status-report README row for THIS report (done alongside it — see below).

Hygiene
26. Purge `~/.cache/ha-zones/` logs once the deploy verifies (they contain no coordinates after the cleanup, only eval logs).
27. Confirm the `dl-before/dl-after.sum` scratch files are the only formatting leftovers and trash them.
28. The repo's CHANGELOG.md staleness (last real entry 2025-07) — decide maintain-or-freeze fleet-wide.

Fleet / tooling (observed in passing, not researched)
29. The Caddy admin-off session (c7eeb8b86 and follow-ups) was mid-flight all evening — coordinate a deploy window with it rather than racing.
30. The broadwell runner session's `tests/test-broadwell-config.nix` was STAGED in the index at report time — per the auto-commit-daemon lesson, a staged foreign file blocks nothing but deserves a heads-up if deploys queue behind it.
31. `nix flake update <input>` (modern form) worked; the deprecated alias trap stays documented — nothing to do.
32. Consider recording "sudo works in some owner-launched sessions, probe first" — already an AGENTS rule; today confirmed once more.
33. The rsync `git ls-files` copy semantics (carries uncommitted tracked-file state) worked well for eval proofs — worth a line in nix-flakes.md.
34. `nix store path-info` on a GC'd path fails confusingly late; the walk's "path is not valid" remains the earliest signal.
35. Keep the frozen-worktree option in mind for future fixture builds — today's calm-window approach was chosen instead because the fixture hash must match the live tree.
36. home-assistant-location secrets: confirm the three location values are real numbers now (they decrypt as strings; the values were never read this session).
37. The labwc-autologin script exists twice (rpi3 + broadwell desktop.nix) — the fixture class touches both hosts' checks.
38. If the quiescence chain (§b2) succeeded, cite its log path in the pipeline row; if not, that is one more churn datapoint.
39. sops-value-types.sh counted 93 declared keyed secrets — the count grows; no action.
40. The `q.log` quiescence probe required ~15 minutes to go calm tonight — window planning for future walks should assume that.

Bigger, only if the owner wants them
41. Split the sops zones file per-zone (one key per zone) if per-zone rotation/editing ever matters.
42. A UI-free zone editor (script wrapping the websocket API) if the owner wants to move zones without sops edits.
43. Extend the seed doctrine to other HA storage collections (assistants, dashboards) on demand.
44. Upstream: propose `outputs`-signature linting for the fleet's Go flakes (a CI check would have caught go-hotspot 199961a at its own repo's gate).
45. Archive-triage this report per the status cadence once its items are drained.

## g) QUESTIONS FOR THE OWNER (not self-answerable)

1. **Zone identity.** The live store holds ONE zone named "Gym, Reception, Packages, or Groceries" (radius 15 m, dumbbell icon). Do you want that kept as-is, or split into four real zones (Gym / Reception / Packages / Groceries)? If split: I need the coordinates (and radii) for Reception, Packages and Groceries — the gym's are in the sops secret already.
2. **Deploy timing.** The feature and both fleet repairs are committed but undeployed. Shall I run `nix run .#deploy` at the next calm window (entry gates permitting), or do you want to hold until the other active sessions (Caddy autopsy, broadwell runner) have landed their waves?
3. **Daemon-pause lease.** The marker failed to hold twice today (commits landed mid-hook while `.tq/daemon-pause` existed), so two of my commits carry heuristic messages. Investigate the daemon's marker handling as a defect, or accept heuristic-message sweeps as the cost of a busy tree?

## Evidence paths

- Eval logs and probes: `~/.cache/ha-zones/` (ctl3/mut3 = the green control + failing mutation pair; selftest-build.log = the 51 s green selftest build; the three dbr-build attempt logs = the churn losses; gol2/gol3.log and the gol-csv outputs = the go-licenses probe).
- Commits (mine or carrying my content): `f19c74f82` (zones feature batch incl. runbook, selftest, negative leg, secret, sops.nix, enable), `90bdcec11`/`1d8f8027e` (domain language), `0d5759269` (go-hotspot float), `9b0b97129` (overlays/shared.nix drop + home-assistant.md, daemon batch), and upstream go-hotspot `ce830ab` (pushed).
- The go-hotspot repair commit message documents the mechanism; the SystemNix half of the repair is `9b0b97129`'s overlays/shared.nix diff.
