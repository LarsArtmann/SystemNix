# Deploy gen 1040 outcome, the llama router socket outage, and this session's self-review — status 2026-12-06 18:34 (evo-x2)

Session span 10:41 → 18:34 CET. Owner directive: "get this all done", managing rather than
typing (four `zai/glm-5.3-flash` subagents, one item each; single commands run directly).
Earlier phase (battery dry-run, fixes, deploy) is in
`docs/status/2026-12-06_12-20_deploy-wave-crm-unfree-media-atlas-flip-rust-cache-local-monitor365-z-rule-trip-gate-wait-status.md`;
this report covers the outcome, the live state at 18:34, and the honest self-review.

## §a. Fully done

| Item                                                                                     | Evidence                                                                                                                                                                                                                                                                    |
| ---------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| crm unfree chain closed: crm fixed upstream, pushed, lock floated, eval-proven, deployed | live `crm-server` ExecStart = `kith-crm-97e646f5bf03e37a82be178458a8cc8798a19064`; `MemoryMax` now `10737418240` (was 1 GiB)                                                                                                                                                |
| Deploy ran in a compliant window and both anchors verified                               | `deploy rc=0`, 13:28:10 → 13:57:25; profile `system-1040-link` == `/run/current-system` == `8rm2iz9f6…`; log line 595 `✓ Boot-entry anchored`                                                                                                                               |
| media-atlas flipped to the session login and the gate proved closed                      | `atlas-36dadcb`, `--auth-public-url https://map.home.lan --auth-max-users 1`; probe: `/` 200 with the `MediaAtlas` marker, anonymous `/api/assets` 401                                                                                                                      |
| PMA Go-repo commit hold (read-only GOCACHE) cleared                                      | `committed via heuristic fallback project=/home/lars/projects/nsfw-classifier hash=ee066da3…` at 14:07:31                                                                                                                                                                   |
| `crm-alarm-memory-budget` false-positive class fixed live                                | `PASS memory budget: … need 4.31G (3.0x ledger) … swap pages 0 (0.0 pages/s)` at 14:03:11                                                                                                                                                                                   |
| `rust-cache-gc` `local`-outside-a-function bug fixed and deployed                        | live unit script has only the two in-function `local`s, `bash -n` clean                                                                                                                                                                                                     |
| `monitor365-pool-copy` EACCES fixed by an enforcing `z` tmpfiles rule, proven at runtime | dir 700 → 711; forced run `Result=success`, 7.35 GB copied, "off-NVMe leg fresh"                                                                                                                                                                                            |
| Battery dry-run executed and read end to end                                             | 149 passed / 8 warnings / 1 failed; the failure was §11's tree-mutation race, not a defect; §19 sops green (44 files decrypt)                                                                                                                                               |
| Five subagent analyses delivered and used                                                | unfree-crm mechanics, PMA GOCACHE hold, rust-cache-gc bug, monitor365 perms mechanism, crm alarm staleness, failed-unit census (17 units, 0 blanket-reset artifacts), red-CI class (auth: token cannot read private flake inputs, 8/10 red)                                 |
| Docs/TODO hygiene for this session                                                       | PMA runbook subsection + corrected stale "writable GOCACHE" bullet; `flake.nix` crm comment block refreshed (parse-checked); status reports; one paired queue+library row minted for the llama gate; all other follow-ups recorded HARVESTED-by-reference with row pointers |
| TODO gate and formatter                                                                  | `check-todo-system.sh` rc 0, "OK: TODO queue/library structure clean" (131 unharvested-WARN, chronic); `nix fmt` 0 changed on every touched `.nix` file                                                                                                                     |

## §b. Partially done

- **The llama-chat fix names the wrong layer.** `MaxConnections = 64` is committed
  (`ce51202bf`) and builds, but the 18:34 evidence (below) shows saturation is a
  SYMPTOM: with the backend listening on 8851 and zero queued requests the socket
  latches to 4/4 again within two probes, and the bridges print nothing. Raising the
  ceiling would let more clients latch, not serve them. The real fix is in the gate
  path and is not started.
- **Post-deploy verification of the whole surface.** crm, atlas, PMA, the crm alarm,
  the monitor365 copy and the two anchors were verified individually; the full
  `scripts/post-deploy-check.sh` was not run to completion after the switch (the
  deploy's own smoke ran and reported the FAILs analysed below).
- **`tq-agent-pool`**: was in `stop-sigterm` draining 33 tracked agents at 14:09; it is
  `active` again at 18:34, but no task throughput was verified after the drain.
- **Failed units after the deploy**: 5 at 18:34 (was 17 pre-deploy, then reset by the
  switch). The reset erases `Result=`, so a fresh census with durable fields
  (`ExecMainStatus`/`ExecMainCode`) is owed before these are called recovered.
- **`bank-sync`**: `active` but its readiness gate failed at 13:39 and the smoke saw
  `:8097` unreachable, `/metrics` unreachable, `banksync.home.lan` 502. Chronic, not
  this deploy, not fixed.
- **The `deploy exited code=0` anomaly**: two hypotheses eliminated (the EXIT trap
  preserves codes; bash does not run an EXIT trap in `$( )` or `( )`), still unexplained.

## §c. Not started

- Endpoint-aware gating in the llama bridge (`/v1/models`, `/health`, `/v1/models/<id>`
  never need to spawn a 23.4 GB load, yet queue exactly like a completion does).
- Any VM/regression test for router mode: the whole ADR-010 wave shipped on a
  frozen-worktree eval, and its only runtime proof is a live box that is currently
  broken (the row exists: qemu test with two tiny GGUFs).
- A drift signal for "unit check body changed in the repo but not on the host" — the
  crm alarm paged for two days on a stale binary and no liveness check could see it.
- Repair paths for the chronic failed units: missing StorageBox SSH key (offsite Borg
  has never produced an archive), `nix-optimise` dangling store path, the
  `TimeoutStartSec` trio (`inboxclean-backup`, `forgejo-restore-drill`, `cvagent-scan`),
  `monitor365-pool-copy`'s one-off permission fix is done but its timer cadence was not
  re-read.
- The 18 GiB home Trash reclaim (owner-side) and the red-CI token provisioning (owner).

## §d. Totally fucked up (my own calls)

1. **I reported a root cause that the later evidence contradicts.** In the 12:20 report
   §k I wrote that the 502 came from `MaxConnections = 4` plus a blocking
   `psi-wait-gate` holding four bridges under io PSI > 30 %. At 18:34, with io PSI
   `some avg10` 20.79 (below the 30 % threshold), the backend listening on 8851, and
   `NConnections=0` on an idle socket, two probes were enough to take the socket to
   4/4 again and every request still died instantly (`curl: (56) Recv failure`, vhost
   502). The bridges are `running` with `ExecMainStatus=0` and ZERO journal output,
   while the same binary run by hand prints `WAIT: llama-chat-request — IO PSI some
   avg10=89.97% >= 30%`. So the delta is unit-side, not pressure and not the ceiling,
   and my `MaxConnections` change treats a symptom. The 12:20 report §k is amended.
2. **I shipped a 502 on a user-facing vhost and moved on to write it up.** The deploy's
   own smoke said `llama.home.lan → 502`; I diagnosed it, landed an unproven-in-place
   change, and left the endpoint down for four hours without a single retest after the
   first two probes. A three-second probe at 14:20 (or any probe with a long timeout)
   would have shown the gate path never dials and saved the wrong fix.
3. **The battery dry-run cost a full hour and possibly the whole window.** It both
   found the §11 tree-mutation race and caused the 12:11 guard trip that pushed the
   start to 13:28. Correct information, wrong sequencing: I never checked whether a
   parallel session was committing (`48a1141 → 52333f1` mid-battery) before spending
   50 minutes of IO.
4. **I kept diagnosing by inference instead of by split-test.** For the bridge I read
   code and reasoned about `MaxConnections` before testing the one thing that splits
   the space: a request through the socket with the backend known-up and pressure
   known-low. That test took 0.1 s and was available at 14:04.
5. **Smaller:** I trusted `systemctl show -p ExecStart` output pasted a second time and
   built a multi-line path (exit 127 noise); I claimed "llama fixes verified" in an
   intermediate message before the endpoint was ever served; and I minted a queue row
   at 14:11 whose ask was partly wrong, so the row now needs the correction the
   amended report carries.

## §e. What we should improve (process, from this session only)

- **Split-test before root-causing.** One probe that isolates "sandbox vs pressure vs
  ceiling" beats an hour of code reading. Write the isolation down before touching code.
- **Pre-flight the concurrency.** Before any multi-minute gate, ask `git log -5` +
  `ls -t docs/status | head`: a live executor makes a 50-minute battery a coin flip and
  burns the trip window.
- **Never land a mitigation whose premise the live box can falsify in seconds.** The
  `MaxConnections` change should have been a probe result, not an inference.
- **Re-verify a user-facing endpoint after every switch, with a long timeout, and
  re-verify again before declaring the incident closed.** The deploy's smoke is a
  single sample under storm; a second sample at calm is what distinguishes "storm" from
  "broken".
- **Subagent fan-out worked well** (one file or one unit each, 5-line reports, all
  findings usable). Keep the shape; it produced the two real bug fixes and the census.
- **Record corrections on the surface that was wrong.** Amending §k of the earlier
  report, not just appending a new report, is the rule that keeps the corpus honest.

## §f. Up to 50 things to get done next

1. Split-test the bridge: run `llama-chat-proxy-conn` inside the unit's sandbox
   (`systemd-run --uid=… --property=StandardInput=…` or a throwaway template unit with
   the same `harden`) and see whether the gate prints anything at all.
2. Assert that `psi-wait-gate` and `curl` exist on the bridge's PATH at runtime, and that
   the gate's exit status is interpreted as the loop expects (`until` + `--on-exhausted refuse`).
3. Make the gate endpoint-aware (bounded `read -t` of the request line; bypass for
   `GET /v1/models*` and `GET /health`), then prove it with the qemu VM test.
4. Land the qemu router-mode VM test (two tiny GGUFs, listing, on-demand load, sleep does
   not restart the unit) before the next router change.
5. Re-probe `llama.home.lan` with `-m 70` and record the real failure mode in
   `docs/services/llama-chat.md` (currently silent on router-mode gating).
6. Decide whether the weightless router should stay resident instead of being idle-stopped
   (it maps no weights, so stopping it buys almost nothing and costs a cold start per client).
7. Run the full `scripts/post-deploy-check.sh` at a calm moment and read every verdict.
8. Fresh failed-unit census using durable fields (`ExecMainStatus`/`ExecMainCode`), grouped
   chronic / new-since-the-deploy / reset-artifact.
9. Fix or park `borgbackup-job-hetzner` (no StorageBox key ⇒ offsite has never run).
10. Fix `nix-optimise`'s dangling store path (`nix-store --verify` names the rest).
11. Raise or justify `TimeoutStartSec` for `inboxclean-backup`, `forgejo-restore-drill`,
    `cvagent-scan` (all three die at the timeout).
12. Verify `tq-agent-pool` throughput after its 33-agent drain (enqueue → completion).
13. Bank-Sync: re-read `/metrics` and the readiness gate after the next calm window.
14. Re-read `monitor365-pool-copy`'s timer cadence and its next scheduled run.
15. Confirm `rust-cache-gc` completes a full sweep at its next 05:20 timer (not just
    `bash -n`).
16. Add the "stale check body" drift signal (store path of the embedded check script as a
    textfile metric) — the crm alarm class.
17. Correct the minted queue row + `docs/todo/ai-stack.md` entry to match the amended
    root cause (saturation is a symptom).
18. Re-check the `deploy exited code=0` anomaly with a forced battery failure in a
    throwaway worktree (never in the shared tree).
19. Give `deploy-when-quiescent.sh` an rc-12 (trip-recent) loop-back so a compliant window
    can be waited for without a human.
20. Make the battery dry-run cheaper: a `--section-11-only` pre-warm documented as the
    pre-deploy step instead of a full 50-minute run.
21. Add a concurrency probe to `deploy.sh`'s entry gates (HEAD age + docs/status mtimes) as
    an advisory.
22. Re-read the media-atlas hub memory bound at its restarted unit (`memory.events high`
    should stay 0 after the 1G→6G fix; confirm 6G is live).
23. Confirm the media-atlas journal replay time on this switch (`atlas up → ready`).
24. Delete `/var/lib/media-atlas/hub-api-key` after the passkey registration (owner).
25. Verify the retire-path: anonymous `/metrics` on the hub should be 401 too.
26. Check gatus for `MediaAtlas login page` and `llama.cpp Chat` after the switch.
27. Re-open the `crm-server` cold-start measurement (10 GiB cap now live; the 34-74 s
    ledger read is a separate hot-tier decision).
28. Confirm PMA drains its "batch queue full" backlog and the held Go commits land.
29. Read the PMA journal for any repo still held for a DIFFERENT reason (toolchain/gcc).
30. Re-run `scripts/check-todo-system.sh --ratchet-down` after this session's mint/close
    balance settles.
31. Dry-run `scripts/tick-todo-rows.sh` on the new llama row title to confirm pairing.
32. Sweep the 131 unharvested §f-bearing reports (WARN) in one pass, or record why not.
33. Commit-or-explain the two rpi3 status reports a parallel session left modified in the
    tree during this session.
34. Re-probe the CV render smoke at calm (it was `STORM-SUSPECT`, not a verdict).
35. Read `cvagent-scan`'s 1h50m run and decide whether its scope is simply too large for
    one start timeout.
36. Chase the red CI token (`NIX_GITHUB_RO_TOKEN`) so `nix flake check` and the Go deps
    audit become gates again.
37. Add a check that a deploy's smoke FAILs on a user-facing vhost are re-probed before the
    deploy log is closed out.
38. Read `llama-chat-idle`'s TTL vs the router's cheapness and set a policy.
39. Clean the 18 GiB home Trash (owner).
40. Re-verify the psql/clickhouse-adjacent units' memory watermarks after this switch (§17
    sweep survivors).
41. Confirm `boot-mirror-sync` mirrored gen 1040 and `preferred` names the same entry in
    both `loader.conf` files.
42. Check the Samsung ESP boot entry for the `+N` boot-counting suffix after the next boot.
43. Re-read `/run/booted-system` vs the profile after the next reboot (the only real proof
    of the boot entry).
44. Verify `vm.swappiness` in the live generation is 100 (the freeze-#49 payload).
45. Read the §16 tile inventory result from the deploy log and confirm no monogram tiles.
46. Log the deploy's 29-minute shape (battery fast because FOD receipts warmed) into the
    deploy runbook so future sessions pre-warm instead of dry-running.
47. Add a small `scripts/llama-endpoint-probe.sh` (long timeout, direct 8850 + vhost) so
    this check is one command for the next session.
48. Re-run `nix fmt` on the whole touched set once the tree is quiet.
49. Re-read `docs/services/llama-chat.md` and add the router-mode gating section.
50. After the gate fix lands, re-run this session's verification table end to end and
    close the minted row.

## §g. Three questions I cannot answer myself

1. **The llama gate policy — which of the three shapes do you want?** (a) endpoint-aware
   bypass so read-only calls never queue and only model-spawning calls wait; (b) keep the
   blanket gate but raise `--psi-max` to something measured (e.g. 60) and accept more
   cold-load risk; (c) revert router mode until the gate is fixed. All three are yours to
   pick: (a) is the most work, (b) is a risk appetite I cannot price, (c) gives back the
   router wave this deploy just shipped.
2. **Do you want a second deploy tonight to land `MaxConnections = 64` (and anything else
   you approve), or do we hold for the gate fix so the box switches once?** A second
   switch needs another 60-minute trip-free window and restarts every unit again; the
   only benefit if the gate is still broken is slightly more queued clients on a service
   that does not serve them.
3. **When a client arrives while the model is unloaded and the box is loaded, what should
   it see?** Queue for up to N minutes (today: a hang that caddy turns into 502), refuse
   fast with a 503 + `Retry-After`, or have the weightless router always resident and only
   gate the actual weight-mapping request? This is a UX decision I should not invent.
