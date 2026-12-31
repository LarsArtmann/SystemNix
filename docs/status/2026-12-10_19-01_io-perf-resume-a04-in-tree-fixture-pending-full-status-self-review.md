# IO-perf plan resumed: A04 walk-cache + oomd cursor edited in tree, parse-green, fixture pending, NOT deployed — full status + self-review

- **Written:** 2026-12-10 19:01 CET, boot `9d597963`, HEAD `a9f07dc06`, repo `/home/lars/projects/SystemNix`.
- **Session:** continuation of the executing plan [docs/planning/2026-12-10_02-42_SUPERB-io-performance-stop-unrequested-readers-keep-the-page-cache-keep-it-so.md](../planning/2026-12-10_02-42_SUPERB-io-performance-stop-unrequested-readers-keep-the-page-cache-keep-it-so.md) (instance `crush-io-perf-2026-12-10T0242`, EXECUTING marker live). The prior session's report: [2026-12-10_17-02](./2026-12-10_17-02_io-perf-plan-execution-a01-a03-landed-not-deployed-full-status-self-review.md). The owner's resume order for this session: "READ, UNDERSTAND, RESEARCH, REFLECT. Break this down… Execute and Verify them one step at a time."
- **Nothing is deployed.** Live generation is still 1043 (2026-12-08 19:21). All changes in this report are in-tree only. The box keeps reading ~400 GiB/day this session already switched off until B02 lands.
- **Self-harvest:** deliberately not harvested into TODO_LIST.md — every direct follow-up below is an in-flight micro-step of the executing plan's §7 (A04.4–A04.8, A05–A09, B01–B03, E-tasks); queue rows would duplicate a plan that is already the dispatch source for this instance. The plan's E04 lands the queue rows at the end (≤3 new rows rule).

## a) FULLY DONE this session

| What | Evidence |
| --- | --- |
| Session start discipline | `scripts/session-start-probe.sh` run 17:41 (3/8 CI workflows green, 3582 open rows, 20 failed units — same fleet picture as the prior session; a red workflow is not a gate). HEAD pinned `12d554828` before first edit; plan file fully re-read (387 lines). |
| journalctl `--cursor-file` semantics proven live (systemd 262, 6 probe batches) | (1) `--since` + `--cursor-file` are **mutually exclusive** — journalctl errors "Please specify only one of…" (kills a one-call seed design). (2) Valid cursor + no new entries → rc 0, 0 lines, cursor unchanged. (3) **Grep-filtered walks still advance the cursor** (empty file + grep-nomatch over 154 entries → 0 lines, rc 1, cursor written 127 B). (4) **Garbage cursor → rc 1 + "Failed to seek to cursor" on stderr + file left UNTOUCHED** — rc 1 sits in the "valid" band, so without detection this is a silent freeze (phantom-green class); handled in the code by shape-validation + stderr grep + self-heal delete. (5) **Hand-written cursor (sed output + newline) is accepted**; a cursor from the oldest 7d entry walked 153 lines, matched 14 kills, advanced to newest. Probe files under /tmp (volatile). |
| A04.2/A04.3/A04.4 CODE: `walk_cached` + `oomd_walk` + routing written into `modules/nixos/services/system-health.nix` | 14 edits applied in one batch: `walk_cached` (44-line function: state file `<status> <count> <epoch>`, TTL 1800 s, mktemp+atomic-mv in textfileDir, fail-open-to-recompute, only exit ≤1 cached) and `oomd_walk` (65-line function: cursor walk with shape-validation, seek-error detection, timeout-keeps-cursor, self-heal-delete on unusable cursor, two-call seed = tail-seek cursor first then the old −24h window count) inserted beside `walk_journal`; the six −24h count walks routed (`forgejo-auth`, `flm-coredumps`, `pma-fb`, `pma-timeouts`, `pma-commits`, `pocket-id`); oomd launch switched from `walk_journal … -24h …` to `oomd_walk`; consume block rewritten to `<status> <count> <mode>` (seed = window fallback, incr = prev + delta) with numeric + mode validation; `prev_oomd` numeric guard added; HELP texts for `system_oomd_kills_total` / `_scrape_errors` updated to the new semantics; `.system_health_oomd_cursor.??????` reaper line added; 2026-12-10 design paragraphs added to the oomd comment blocks. |
| Verification done so far | `nix-instantiate --parse` on the module: **rc 0**. Extraction harness proven: both functions extracted from the module text via the sed anchor + `''$`-unescape pattern and pass `bash -n` (44 / 65 lines) — the same real-block doctrine as `scripts/test-system-health-freshness.sh`; the `${textfileDir}` seam works for the new functions exactly as for the freshness blocks. |
| Consumer-safety research for the oomd semantics change | Gatus asserts only `system_oomd_kills_alert 0`, `system_oomd_kills_scrape_errors 0`, and metric PRESENCE (`pat(*system_oomd_kills_total*)`) — no value threshold anywhere; no SigNoz rule references oomd (grepped all signoz/gatus modules). `_recent`/`_alert` semantics (delta since last collection) are unchanged, so the alerting contract holds. |
| Unit sandbox confirmed sufficient | The collector runs as root with `CAP_DAC_READ_SEARCH CAP_FOWNER`, `ReadWritePaths=/var/lib/prometheus-node-exporter/textfile_collectors` — the cursor file and walk-cache state files need NO sandbox change. The rendered script runs under `errexit + nounset + pipefail` (read from the live store script head), so the existing `\|\| status=$?` exit-code contract carries over. |

## b) PARTIALLY DONE

| What | State | Missing |
| --- | --- | --- |
| **A04 (system-health scans)** | Code complete, parse-green, extraction-verified (see above). | (1) The **behavioral fixture does not exist yet** — `scripts/test-system-health-walk-cache.sh` (walk_cached: fresh/stale/corrupt/failed/boundary 1799/1800; oomd_walk: seed / incr 0,1,0 / garbage cursor / seek-fail deletes cursor / timeout 124 keeps cursor; consume block: seed/incr/failure/hold-at-last-known arithmetic) — the plan's A04.4 acceptance ("a fixture of three runs counts 0, 1, 0") is unmet. (2) Not pinned as a flake check in `flake/parts/checks/selftests.nix`. (3) `system-health-freshness-selftest` and `system-health-rendered-unique` not yet re-run against the edited module. (4) writeShellApplication's **shellcheck checkPhase not yet run** (SC2312/SC2155 shapes in the new code are house-mirrored but unproven — the build in A04.7/B01 is the gate). (5) Eval of the rendered `ExecStart` not yet run. (6) **Three scope runs with `Consumed` bytes (A04.7) not done.** (7) Metric-name parity check not done. |
| A04.5 (papdashboard −1h pair) | Decision made: UNCHANGED (the pair is a 1-hour detector; caching would violate the every-2-min detector class; the `:925` last-ok walk already uses `--reverse -n 1`). | The note was planned for the commit body — the daemon already committed the tree (see d), so the note lives here + will be cited in the plan §12 log line instead. |

## c) NOT STARTED (this session; order per plan §6/§7)

A05 (signoz-evaluator-deadman newest-match), A06 (llama-vlm idle: Q6 probe + cursor + gap guard + timeouts + 4 verdict cases), A07 (mail-relay/usb-flap `since=0` clamp + in-journalctl grep; Q7), A08 (monitor365 watchdog walk-timeout + canary in-grep), A09 (clickhouse timers multi-query/HTTP + niri 600 s window), B01 (frozen worktree toplevel proof), B02 (gated deploy), B03 (post-switch read verification), C01–C05, D01–D05 (D01/D02/D03/A02-push gated on owner answers), E01–E05. Inventories for all exist in plan §7.

## d) TOTALLY FUCKED UP (honest ledger — nothing data-loss class; three real defects to fix)

1. **The A04 edit landed in a daemon heuristic commit before its fixture existed.** `git show --stat 6ae62b2a2`: `chore: auto-commit 1 changed file(s) (heuristic)` carrying ONLY `system-health.nix` (154+/13−). Two foreign commits landed on top (`edaa49f74`, `a9f07dc06` — a foreign status report), so the amend-forward repair is **forbidden** (2026-11-15 rule: never rewrite a commit carrying foreign files). The work is attributable only via this report + the plan §12 line (will cite rev `6ae62b2a2`). Consequence: unproven logic (the oomd cursor state machine) sits in a tracked commit with no behavioral fixture — exactly the class the house fixtures exist to prevent. Fix: write the fixture FIRST in the next work block; if it finds a bug, the fix lands as a proper pathspec commit on top.
2. **Em dashes in new source text.** The inserted `walk_cached`/`oomd_walk` comments use "—" (house file convention is full of them, but the binding rule for NEW text is no em dashes). ~8 occurrences to replace with semicolons/parentheses. Trivial fix, must land before A04 is called done.
3. **Tree-state discipline gap mid-session:** HEAD was pinned once (17:41) before the edit; the daemon committed my file at ~18:0x without me noticing until the report-time `git status` — the "re-pin before every write" rule was followed for the edit but the post-edit sweep (`git show --stat HEAD` after each batch) was not. No harm this time (single-file commit, verified now), but the race window was real.

## e) WHAT WE SHOULD IMPROVE

- **Fixture-first for stateful logic.** The oomd cursor is a state machine with 6 probed transitions; it should have been pinned by a fixture before the module edit, not after. The plan's own step order (A04.6 after A04.2) is edit-first — worth inverting for stateful functions in future plans.
- **Daemon-commit sweep after every edit batch** (1 command: `git show --stat HEAD`) — this session proves it fires within minutes.
- The probe evidence (journalctl cursor semantics on systemd 262) is only in this report; the fixture comments carry the conclusions, but the probe SCRIPTS are gone (/tmp). If the fixture documents the probed behaviors in comments (it will), that is sufficient — no need to keep probe scripts.
- `printf --` / mvdan/sh traps from prior sessions did not bite this session (all heavy logic went through files and real bash).

## f) NEXT THINGS (up to 50, ordered)

1. Fix the em dashes in the new comments (d.2).
2. Write `scripts/test-system-health-walk-cache.sh` (walk_cached legs: no-cache/fresh/1799/1800/corrupt/failed-status/walk-failure-no-cache; oomd_walk legs: seed/two-call order/incr 0-1-0/garbage-cursor→seed/seek-fail→delete+status2/timeout124→keep; consume legs: seed/incr/failure-hold/corrupt-prev).
3. Pin it as `system-health-walk-cache-selftest` in `flake/parts/checks/selftests.nix` beside the freshness selftest.
4. Add static wiring pins: the six `walk_cached "$WALK_DIR/…"` routes present, the six old `walk_journal` routes ABSENT, TTL literal 1800 in-block, cursor filename, HELP lines updated.
5. Run the fixture live; fix anything it finds (proper pathspec commit).
6. Run `scripts/test-system-health-freshness.sh` against the edited module (must stay green — my blocks don't touch freshness).
7. Run the `system-health-rendered-unique` check (eval; must stay green).
8. Eval the rendered `systemd.services.system-health-metrics.serviceConfig.ExecStart` (scope to the unit, not the whole map).
9. Build the script derivation (writeShellApplication checkPhase = shellcheck gate) via the ExecStart store path.
10. A04.7: three scope runs (`sudo -n systemd-run --scope --remain-after-exit -p MemoryAccounting=yes -p MemoryMax=4G -p IOAccounting=yes …`), read `Consumed`, assert ≤300 MiB each.
11. Metric-name parity: diff metric names of one live `system_health.prom` before/after a scope run (every name present).
12. Append the plan §12 A04 line (cite rev `6ae62b2a2` + fixture results + scope bytes + A04.5 note).
13. A05: read `signoz-evaluator-deadman.nix:70-115`; switch line-88 walk to `--reverse -n 1`, drop `tail`; scope A/B old-vs-new (same verdict, <20 MiB); commit.
14. A06.1: probe `llama-vlm.nix:208` vs `_llama-idle-activity.nix:60-62` in two scopes (answers Q6).
15. A06.2–A06.4: `--reverse -n 1` + `timeout 30` on the vlm walk; cursor file + gap guard on the idle-activity walk.
16. A06.5: four constructed cases (idle/active/missed-run/corrupt-cursor) vs old logic.
17. A06.6–A06.7: three runs <50 MiB; `tests/test-llama-chat-accelerator.nix` green; commit.
18. A07.1–A07.2: read both collectors' state handling; read the live state files (answers Q7 — `since=0` replay).
19. A07.3–A07.4: clamp `since=0`/non-numeric to the seed window; `--grep` inside journalctl.
20. A07.5–A07.6: run `scripts/test-mail-relay-verdicts-collector.sh` + `scripts/test-usb-flap-collector.sh`; two scope runs each <100 MiB; commit.
21. A08.1: monitor365 watchdog `timeout 60` around the walk (budget+timeout already landed in A03).
22. A08.2–A08.4: inboxclean-canary `--grep` inside; eval + `bash -n`; scope runs <100 MiB; commit.
23. A09.1–A09.2: read the clickhouse timer scripts; one budgeted scope run each.
24. A09.3: if >300 MiB: multi-query per run or HTTP.
25. A09.5: niri-health filter-inside + 600 s state window.
26. A09.6: scope runs <200 MiB; `niri.prom` present; commit.
27. B01.1–B01.2: commit any residue; `git worktree add --detach ~/.cache/io-perf/wt <rev>`.
28. B01.3–B01.4: toplevel `--keep-going --no-link` (background); read result; foreign reds reported not repaired.
29. B01.5: stale FODs → `scripts/fod-hash-diff.sh <log> --apply` if any are mine.
30. B02.1–B02.3: read live gen/guard-trip-age/PSI; `deploy-when-quiescent.sh --probe` then `--fire`.
31. B02.4–B02.6: deploy log tail (exit 0, `✓ Boot-entry anchored`), anchor trio check, classify any refusal.
32. B03.1: overview cgroup `io.stat` flat over 15 min; 0 hotspot commits in journal.
33. B03.2: every timer's last three `Consumed` lines under budget.
34. B03.3: `scripts/post-deploy-check.sh` green; Gatus "Overview" + "Overview vHost".
35. B03.4: before/after table into plan §12.
36. E01: `scripts/collector-read-budget.sh` + selftest (900 MiB fixture FAILs) + wire as next numbered section of pre/post-deploy + flake check pin.
37. E02: top-reader textfile metric, `workingset_refault_file` rate, `memory.events high` growth, SigNoz panel + alert, budget lint beside `journal-glob-lint` + negative case.
38. E03: land `io-since-boot-census.sh` + `io-request-stages.sh` with fixtures as flake checks.
39. E04: runbook §11 in `docs/agents/stability.md`, AGENTS.md bullets, CHANGELOG, FEATURES, ≤3 queue rows.
40. E05: 24 h re-census, O1/O2 table, final status report, `scripts/plan-marker.sh <plan> done`, commit, push (owner step 8 of the original brief).
41. C01: thrash-unit budgets (tq-agent-pool, cv-server, cvagent-scan, llama-chat) + Q1 (zram swap-in vs io PSI).
42. C02: papdashboard 51 MiB SQLite re-read diagnosis.
43. C03: forgejo mirror sync schedule/IO tier/16-fold read amplification.
44. C04: journal volume top talkers (systemd's 20,389 lines/h).
45. C05: build-admission wiring (needs G4 ask).
46. D04: buildcache queue depth/UAS measurement (G6 default: measure only).
47. D05: QLC root 7 KiB read attribution (Q3).
48. D01 trim gate / D02 scheduler A/B / A02 upstream push — all parked on owner answers (see g).
49. Watch the oomd metric after deploy: first run seeds from the window; confirm `system_oomd_kills_total` present and `scrape_errors 0` (Gatus will hold it).
50. Post-deploy: confirm the walk-cache state files appear in textfileDir and the `-mmin +120` reaper sees the tmp pattern (corpses class).

## g) QUESTIONS FOR THE OWNER (cannot be answered from here)

1. **G2 (trim):** gate `fstrim` on IO pressure + `x-systemd.notrim` on the USB cache mounts, keep weekly? Recommended yes (F15: it ran into the storm for >90 min).
2. **G3 (scheduler):** may I run the one-hour runtime A/B on `nvme1n1` (none / mq-deadline / bfq, restored after)? Recommended yes (BFQ stays the rule unless the measurement wins).
3. **G5 (upstream):** push the one-hunk overview fix (discovery commit no longer launches a fleet hotspot pass) to `~/projects/overview` and float the SystemNix input after? Recommended yes (the defect costs any consumer ~280 passes/day).

---

**Session paused after this report per the owner's instruction.** The single highest-leverage next act remains the same as the prior session: land A04's fixture + verification, then A05–A09, then B01→B02 — the deploy is what switches the ~400 GiB/day of already-written fixes on.
