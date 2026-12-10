# IO-performance plan execution: A01 + A03 landed (40 %+ of all reads switched off in tree, deploy pending) — full status + self-review

- **Author instance:** crush-io-perf-2026-12-10T0242 (continuation session, 04:38–17:02 CET).
- **Plan:** `docs/planning/2026-12-10_02-42_SUPERB-io-performance-stop-unrequested-readers-keep-the-page-cache-keep-it-so.md` (EXECUTING marker live).
- **HEAD at authoring:** `794ffe866` (master). Tree clean. HEAD moved `cfdf2383a` → `794ffe866` during the session (auto-commit daemon + parallel sessions).
- **Live generation:** still 1043 (switched 2026-12-08 19:21). **Nothing is deployed.** Every change below is in tree only; the reads continue until B02 lands.

---

## a) FULLY DONE

1. **Chat report delivered (owed deliverable from the planning session).** The Pareto result and the 27-task table were reported in chat with the measured headline facts (overview 29.42 TiB / 40 %; timers 17.5 TiB / 23.9 %; the budget A/B). The plan file §3/§6/§7 remains the authoritative full version.
2. **A01 — overview hotspot precomputation OFF (owner ruling executed).**
   - `platforms/nixos/system/configuration.nix:2391-2405`: `hotspotSource = ""`, `hotspotRefreshInterval` deleted, comment rewritten with the ruling, the 29.42 TiB / 40 % / 7.3-day numbers and the nobody-reads-it fact.
   - `modules/nixos/services/overview.nix`: the entire hotspot support removed — `goHotspot`, `hotspotEnabled`, `gitSafeConfig`, the `hotspotCommand` pin, the tmpfs-home + projects-bind sandbox (`TemporaryFileSystem`/`BindReadOnlyPaths`/`ProtectHome = mkForce false`), the `ioTier.background` merge, `path = [ git ]`, the `HOME`/`GIT_CONFIG_GLOBAL` env, plus the now-dead `projectsDir` binding and the `ioTier` import. A comment marks where it went, why, and what re-enabling requires.
   - **Verified by eval** (A01.4 done-when met): rendered `serviceConfig` has NO `TemporaryFileSystem`, NO `BindReadOnlyPaths`, `ProtectHome = "read-only"` (upstream default restored); rendered `environment` has NO `OVERVIEW_HOTSPOT_*` keys at all.
   - Docs corrected: `docs/services/overview.md` (routes table marked OFF, code-risk bullet rewritten with the mechanism + numbers + re-enable path), `FEATURES.md:90`, `docs/DOMAIN_LANGUAGE.md:102`.
   - All committed (daemon heuristic commits — see d).
3. **A03 — memory budgets for the ten journal walkers (D2), eval-verified.**
   - `system-health-metrics` 256M→**4G** (`system-health.nix`); `signoz-evaluator-deadman` 256M→**2G**; `llama-vlm-{cap,e4b}-idle` 512M default→**2G** (`harden { MemoryMax = "2G"; }`); `inboxclean-canary-metrics` 64M→**512M**; `mail-relay-verdicts` 128M→**512M**; `usb-flap-metrics` 128M→**512M**; `signoz-coverage-metrics` 256M→**2G**; `signoz-migrator-guard-metrics` 256M→**2G**; `niri-health-metrics` 1G→**2G**; `monitor365-server-watchdog` **unbounded→1G + `harden {}` + `TimeoutStartSec = "2min"`** (was the only walker with no limit, no harden, no timeout).
   - Every edit carries a dated comment citing the unit-budget-thrash mechanism and the measured A/B.
   - `lib/systemd.nix`: the PAGE-CACHE CHARGE RULE added to the header (a cgroup is charged for file pages it touches; small budgets turn journal walks into cold re-reads; 512M–4G for walkers; pointer to stability.md "Unit-budget thrash").
   - **Verified:** `nix-instantiate --parse` rc 0 on all eleven edited files in one call; one eval returned all ten `MemoryMax` values matching D2 exactly (including both llama-vlm idle units).
   - Committed.
4. **A04 preparation complete:** the full 13-call journalctl inventory of `system-health-metrics` read and re-confirmed live (11 `walk_journal` sites at `:768/:782/:827/:833/:834/:846/:852/:879/:940/:941/:1396`, the `-72h --reverse -n 1` papdashboard newest-match at `:925`, the kernel `-24h` oom-kill raw scan at `:971`); the persistent state-file pattern (`.system_health_*_state` in the textfile dir, mktemp + atomic `mv`) and the oomd consume block (`:1383-1424`) understood. No edit made yet.
5. **Session discipline followed:** session-start probe run (3/8 workflows green, 18 failed units, backlog 3583 open / +3 in 7 d, pool budget 0 today); HEAD pinned before every write; content re-pinned after every daemon sweep; every edit parse-checked in the same tool batch; commits attempted by pathspec only.

## b) PARTIALLY DONE

- **A04 (`system-health-metrics` scan cadence + cursor):** reading/analysis complete, edit NOT started. The design is fixed by plan D4/D5 (six `-24h` count walks → `walk_cached` with 1800 s state TTL; oomd total by `--cursor-file`; papdashboard `-1h` pair stays unchanged per A04.5).
- **A05–A09:** all file/line inventories exist (subagent reports from the planning session, embedded in the plan §7 micro-steps). No edits started.
- **Execution log:** A01 and A03 lines appended to plan §12 and committed. No lines yet for A04+ (nothing to log).

## c) NOT STARTED

- A04 edit, A05 deadman newest-match, A06 vlm-cap idle, A07 mail-relay/usb-flap replay clamp, A08 watchdog+canary in-journalctl grep, A09 clickhouse timers + niri.
- B01 frozen-worktree proof, B02 gated deploy, B03 post-deploy read verification.
- C01–C05 (budget-thrash units, papdashboard, forgejo sync, journal volume, build admission), D01 trim gate, D02–D05, E01–E05, A02 upstream fix.
- The 24 h re-census (E05) and the plan-done marker flip.

## d) TOTALLY FUCKED UP / went wrong (all recovered, none data-losing)

1. **One multiedit edit failed on a box-drawing dash count** (the `── Code-risk hotspots ──…` header: 37 `─` chars, I mistyped the count). Recovered by counting the glyphs with awk and re-anchoring; nothing corrupt.
2. **The edit tool refused edits on files not yet View-read this session** (FEATURES.md, DOMAIN_LANGUAGE.md, signoz-evaluator-deadman.nix, llama-vlm.nix, and others). Cost one round trip each; recovered by viewing first. Should have viewed before editing as the house rules require.
3. **The daemon committed my in-flight work at least five times.** Worst instance: my A03 plan-log pathspec commit raced the daemon — the pre-commit hook ran 1m47s, and by its end the daemon had already committed the staged plan file (with a foreign `docs/services/ai-meter.md` change riding a neighbour commit), so my commit died "no changes added". The log line IS in HEAD (daemon commit), nothing lost, but the properly-messaged commit does not exist; the work lives under heuristic `chore: auto-commit` messages.
4. **Foreign session files keep riding the same daemon batches** (`oauth2-proxy.md`, `extra1-apfs-copy.sh`, `ai-meter.md`, plus `docs/agents/storage.md` from the planning session). Never committed by me, but the mixed batches are why no amend-forward repair was safe (the 2026-11-15 rule: an amend absorbs foreign files).
5. **My A03 verification eval was over-broad** (the `llama-vlm-idle` sub-expression mapped EVERY service instead of just the two idle units). It still returned the ten values I needed, but it made a 1m11s eval heavier than necessary and the JSON output was ~9 KB of noise.
6. **A plan-vs-reality deviation had to be adjudicated on the fly:** plan D1 said `hotspotSource = "off"`, but upstream renders `OVERVIEW_HOTSPOT_*` env keys for any non-empty value; only `""` renders none — and the plan's own A01 done-when demands no such keys. I chose `""` (upstream default, semantically identical, upstream module.nix:180-187) and recorded the deviation in the plan §12 log. Correct call, but it is a silent contract change if you only read D1.

## e) WHAT WE SHOULD IMPROVE

1. **Pathspec commits are losing the race to the daemon whenever the pre-commit hook is slow** (1m47s–2m18s hook vs ~10 min daemon cadence, but the window between staging and hook-completion is enough when a sweep lands). Improvement candidate: stage + commit with the hook's slow legs pre-validated (parse+eval already done standalone), or accept heuristic messages for module files and reserve pathspec commits for docs/plan files (fast hook path). Not decided — the daemon's design accepts heuristic batches.
2. **multiedit against files with box-drawing comment banners needs the glyph count verified first** (`awk … gsub(/─/)`) before trusting a transcribed `old_string`. One-line addition to my own discipline.
3. **View-before-edit must be treated as a hard prerequisite, not a retry loop** — the tool enforces it and I burned ~6 failed calls relearning it.
4. **Verification evals should be scoped to exactly the ten units** (attribute list, not a whole-`systemd.services` map). Cheaper, faster, less noise.
5. **The plan's gates should be asked EARLY, not when their task comes up, for anything needing owner latency** (G2 trim, G3 scheduler, G4 build admission, G5 upstream push, G7 GTT): they can be answered while the executor works on A-tasks, so D01/A02/C05 never block.
6. **The `fstrim` weekly storm (F15) will fire again next Thursday (2026-12-17 ~00:56+) if D01 has not landed by then** — trim runs are still un-gated on the live generation.
7. **Until B02 deploys, the box keeps reading ~10 TiB/day that this session already switched off in tree.** The deploy (B01/B02) is now the single highest-leverage act; every hour of delay costs ~400 GiB of reads (40 % of 10.08 TiB/day).

## f) Next up to 50 (plan tasks first, in execution order; plan §6/§7 owns the detail)

1. A04.2 add `walk_cached` (state `<status> <count> <epoch>`, 1800 s TTL) beside `walk_journal`
2. A04.3 route the six `-24h` count walks (forgejo-auth, flm-coredumps, pma-fb, pma-timeouts, pma-commits, pocket-id) through `walk_cached`
3. A04.4 oomd total via `--cursor-file` (ReadWritePaths; first run falls back to the window)
4. A04.5 papdashboard `-1h` pair: keep unchanged (note in commit)
5. A04.6 run `system-health-rendered-unique` + freshness selftests
6. A04.7 three sandboxed runs of the built script ≤300 MiB each
7. A04.8 commit by pathspec
8. A05.2 deadman `--reverse -n 1`, drop `tail` (`signoz-evaluator-deadman.nix:88`)
9. A05.3 old-vs-new query in two root scopes; verdict equal, new run <20 MiB
10. A06.1 measure which vlm idle call reads the 3.8–4.6 GiB (Q6)
11. A06.2 `llama-vlm.nix:208` → `--reverse -n 1` + `timeout 30`
12. A06.3 `_llama-idle-activity.nix:60-62` cursor + gap guard
13. A06.4 `timeout 30` on the second call
14. A06.5 four constructed cases equal the old logic's verdicts
15. A06.6 three runs <50 MiB; A06.7 accelerator test green; commit
16. A07.3 clamp `since=0`/non-numeric state to the seed window
17. A07.4 move `--grep` inside `journalctl` in both collectors
18. A07.5 both collector selftests green; A07.6 two runs each <100 MiB
19. A08.1 watchdog journal walk: `timeout 60` + in-journalctl grep
20. A08.2 canary `--grep` inside; A08.4 one run each <100 MiB
21. A09.3 clickhouse timers: multi-query or HTTP if still >300 MiB
22. A09.5 `niri-config.nix:308` filter inside + 600 s state window
23. B01.1 commit phase A; note the rev
24. B01.2 `git worktree add --detach ~/.cache/io-perf/wt <rev>`
25. B01.3 toplevel build `--keep-going --no-link` (background, ~35–90 min)
26. B01.4/B01.5 read result; feed stale-FOD log to `fod-hash-diff.sh --apply` if any
27. B02.1 read live generation / deploy log / guard-trip age / PSI / trim state
28. B02.2 `deploy-when-quiescent.sh --probe`
29. B02.3 `--fire` (rc-classified; 12/13/1 handling per plan B02.6)
30. B02.4–B02.5 boot-entry anchor + profile agreement
31. B03.1 overview `io.stat` flat over 15 min; 0 hotspot commits in journal
32. B03.2 every timer's last three `Consumed` lines under budget
33. B03.3 `post-deploy-check.sh` + Gatus green
34. B03.4 before/after table into plan §12
35. E01 `scripts/collector-read-budget.sh` + fixture + flake pin (can start in parallel with phase A)
36. E02 top-reader + refault-rate metrics, SigNoz alert, budget lint beside `journal-glob-lint`
37. E03 land the census + request-stage scripts as flake checks
38. C01 budget-thrash units (tq-agent-pool, cv-server, cvagent-scan, llama-chat) + Q1 zram/PSI measurement
39. C02 papdashboard 51 MiB DB re-read burst
40. C03 forgejo mirror sync off busy hours + IO tier
41. C04 journal volume: quiet per-request health logs only
42. C05 build-load admission behind G4
43. D01 trim: pressure gate + `x-systemd.notrim` on the two USB cache mounts (G2)
44. D02 scheduler A/B on nvme1n1 at runtime, restored (G3); D03 only on a measured win
45. D04 buildcache bridge queue depth / UAS answer; D05 QLC root 7 KiB reader census
46. A02 upstream overview fix: remove `asyncEnrich()` from the discovery-commit path + test (G5), then float the input
47. E04 runbook/stability.md method section, AGENTS.md bullets, CHANGELOG, queue rows (≤3 new; row 60 points here)
48. E05 re-census after 24 h, "now/target/measured" table for O1–O5, status report with self-review
49. `scripts/plan-marker.sh <plan> done`; final commit + push (step 8 of the original brief)
50. TODO harvesting: this report's §f is deliberately NOT harvested into TODO_LIST.md at authoring time because the plan file (EXECUTING) owns the task list and the queue is already at 3583 open rows; E04 mints the ≤3 queue rows that point at the plan.

## g) Questions I cannot answer myself

1. **G2 (the trim, asked once before on 2026-11-27):** may D01 gate the weekly `fstrim` on io PSI (skip while `some avg10` is high, catch up on the next calm day) and take the two USB build-cache mounts out of the walk via `x-systemd.notrim`? Recommended default: yes to both; the trim ran >90 min inside the 2026-12-10 storm.
2. **G3 (scheduler):** may I run the one-hour runtime A/B on `nvme1n1` (`bfq` vs `none` vs `mq-deadline`, restored afterwards, tier probe included) to close Q2? BFQ stays the rule unless the measurement wins and you approve the change.
3. **G5 (upstream):** the overview defect (`discovery_cache.go:650` launching a fleet pass per 5-minute commit) costs any consumer ~280 unrequested passes a day; the fix is one hunk + one test in `~/projects/overview`. Do you approve the push (from that repo, per its own conventions) so SystemNix can then float the input, or should A02 stay a local commit?

---

**Execution state:** paused here per instruction. A04 is the next edit (b.1); B02 is the single act that turns the landed −40 % into real reads stopped. Nothing on the host was mutated this session beyond repo files; no unit was stopped, no deploy forced, no gate bypassed.
