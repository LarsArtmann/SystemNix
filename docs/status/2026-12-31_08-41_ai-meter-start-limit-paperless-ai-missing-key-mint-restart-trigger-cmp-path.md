# ai-meter start-limit after paperless-ai client: missing runtime-minted key, mint restart trigger and cmp PATH fixed (in tree, deploy pending)

Date: 2026-12-31 08:41 CET
Host: evo-x2
Commit: in tree at `056a1c7a1` (module) and `8302e7832` (runbook), auto-committed; no deploy yet from this session (a concurrent switch is in flight since 08:01)

## Summary

The user pasted an SSH shell where `systemctl restart ai-meter.service` failed with `start-limit-hit` on evo-x2. Journal showed every start exited at config validation:

`client paperless-ai: read key file: open /run/ai-meter-keys/config/paperless-ai: no such file or directory`

The `paperless-ai` client (added to `services.ai-meter.clients` on 2026-12-30) had been rendered into the daemon config, but the `ai-meter-keys` runtime mint had never written its key because the unit is a oneshot with `RemainAfterExit=true` and stayed `active (exited)` from the older script. The live unit file already pointed at the new mint script (`q9abic…`, 10 `paperless-ai` references), but the unit had not re-run since 06:54:40 (in fact that 06:54 run had the old script `4qzx…`). Restarting `ai-meter-keys` minted `/run/ai-meter-keys/paperless-ai` (+ `.env`, + `config/paperless-ai` mirror), then `systemctl reset-failed ai-meter && systemctl start ai-meter` succeeded; `/health` answers `{"status":"ok"}` and both units are `active`.

Second defect found in the same log line: the mint script's `runtimeInputs` was only `pkgs.coreutils`, but `persistentMint` calls `cmp` (diffutils). Every run logged `cmp: command not found`; it converged only by accident because `! cmp -s …` is true when the command is missing. Added `pkgs.diffutils` to `runtimeInputs`.

Underlying fix in tree: `systemd.services.ai-meter-keys.restartTriggers = [ mintScript ]` (module `modules/nixos/services/ai-meter.nix`), so a changed mint script (new/removed client, fixed step) re-runs at the switch before `ai-meter` restarts (`Requires=` + `After=`). Runbook trap added to `docs/services/ai-meter.md` line 260.

## Work state

### a) FULLY DONE

- Diagnosed the `ai-meter` start-limit: missing `paperless-ai` key file in `/run/ai-meter-keys/config/paperless-ai`; 5 restarts in 21.7 s then start-limit-hit.
- Restored the service live: `systemctl restart ai-meter-keys` minted `paperless-ai` key/env/mirror at 08:36:42; `reset-failed` + `start ai-meter` → active, `/health` = ok.
- Fixed the mint PATH bug: added `pkgs.diffutils` beside `pkgs.coreutils` in `mintScript.runtimeInputs`.
- Added `ai-meter-keys.restartTriggers = [ mintScript ]` so a changed mint script re-runs on switch; evaluated on evo-x2: unit text now carries `X-Restart-Triggers=…` and `restartTriggers` resolves to the new mint store path.
- Documented the trap and the `cmp` bug in `docs/services/ai-meter.md` Traps.
- Parsed the module with `nix-instantiate --parse`; evaluated the unit rendering on evo-x2.
- Verified live files: `/run/ai-meter-keys/paperless-ai` (paperless:paperless 0400), `paperless-ai.env`, `config/paperless-ai` (ai-meter:ai-meter 0400).

### b) PARTIALLY DONE

- Tree fix is committed by the auto-commit daemon (`056a1c7a1`, `8302e7832`) but **not deployed**; the live host runs the old generation's unit files (though manual keys restart fixed the runtime state). The next completed deploy will carry the restart trigger + diffutils PATH.
- Verification of the new mint derivation: only eval/parse done; the new mint script (with diffutils in PATH) was not built or executed. `cmp` availability in the new derivation is asserted by construction, not run.
- Regression coverage: no test leg added to `tests/test-ai-meter.nix` for the restart trigger or for running the mint twice with `cmp` present.

### c) NOT STARTED

- No new test case pinning `ai-meter-keys.restartTriggers` / mint PATH in `tests/test-ai-meter.nix` or negative legs.
- No VM/unit test of "add a client → switch → key minted before daemon start".
- No deploy of the tree fix from this session (blocked by another session's in-flight switch and the deploy gates).
- Did not investigate why the `08:14` deploy failed (`Unit nixos-rebuild-switch-to-configuration.service was already loaded`) or why profile `system-1102-link` points at `rbfris…` while `/run/current-system` is `nk1cn3dq…` (anchor mismatch) — another session owns those.

### d) TOTALLY FUCKED UP

- Nothing destructive or wrong was done; no data lost, no process killed. The only process-level action was restarting `ai-meter-keys.service` and `ai-meter.service` (intended fix). No `rm`, no checkout/restore, no manual activation.
- Mild failure of process: I initially assumed `systemctl start ai-meter-keys` would re-run the mint, but because it is `active (exited)` a plain `start` is a no-op; had to `restart` explicitly. I should have noticed that immediately from `RemainAfterExit=true`.
- Mild oversight: I edited and evaluated without checking the concurrent `switch-to-configuration` job list first; vision of the stuck switch came only while checking generations. Not harmful, but a deploy attempt would have failed as it did at 08:14.

### e) WHAT WE SHOULD IMPROVE

- The deploy path's "provisioner loop" is the second net only: `switch-to-configuration` itself must re-run changed `RemainAfterExit` oneshots via `restartTriggers`, or a failed/partial switch leaves new config referencing keys that were never minted (this incident).
- The mint should fail loudly when `cmp` is absent (shellcheck/runtimeInputs test), rather than letting `! cmd` invert a missing binary into success. Any `if ! tool …` needs a `command -v` or a test that runs it.
- Add a VM test leg: run the mint when only the persistent key differs and when a new runtime client is present; assert no `command not found` and that restart/cmp works.
- When a service is in start-limit-hit after a failed deploy, always read the unit's own journal line first (here it named the exact config/key error) before touching `reset-failed`.
- Track deployments started by other sessions: a stuck `switch-to-configuration` holds the `nixos-rebuild-switch-to-configuration.service` transient unit and makes any deploy fail with "already loaded"; check `ps`/`ListJobs` before a deploy, and do not start a second one blindly.
- The profile/current-system mismatch (`1102-link` → `rbfris…`, `/run/current-system` → `nk1cn…`) should be checked and anchored by its owner; a reboot before repair reverts the running system.
- Report the actual deploy state of a fix accurately: "in tree, auto-committed, not yet live via deploy" vs "live state restored manually".

### f) UP TO 50 THINGS TO GET DONE NEXT

1. Deploy the tree fix (after the concurrent switch settles) and verify `X-Restart-Triggers` on the running `ai-meter-keys` unit.
2. Build the new `ai-meter-keys-mint` derivation and run it once to confirm `cmp` resolves and no `command not found` is logged.
3. Add a test in `tests/test-ai-meter.nix` that asserts `ai-meter-keys.restartTriggers` names the mint script.
4. Add a VM leg that adds/removes a runtime client and asserts the mirror key exists before `ai-meter` starts.
5. Add a test that the mint's `runtimeInputs` include `diffutils` (or run `cmp` in the script under a clean PATH).
6. Audit other `writeShellApplication` scripts for missing `diffutils`/`procps`/`findutils` when using `cmp`/`ps`/`find` under `runtimeInputs`.
7. Audit all `if ! …` command-presence assumptions that mask `command not found` (the `cmp` class).
8. Review other `RemainAfterExit` oneshots whose script/config changes: add `restartTriggers` where missing (e.g. `forgejo-hermes-token`, `hot-user-caches-nix-bootstrap`, `crush-hot-db-migrate`, `netbird-evox2-login`).
9. Check the `ai-meter` runbook line 68's claim that deploy.sh re-runs the keys unit against the actual loop gating (`is-enabled`).
10. Confirm the `08:14` deploy log failure root cause and whether another deploy since 08:30 succeeded/anchored.
11. Verify `readlink /run/current-system` equals the newest `system-N-link` before any reboot; repair the anchor if the mismatch is real and not an in-flight switch.
12. Read the newest 08:41 deploy log (`/var/log/systemnix-deploys/2026-12-31_08-41-45.log`) and follow its outcome.
13. Wait for / monitor `post-crash-calm-gate.service` (memory guard tripped 29 min ago, 60-min wait) blocking the 08:01 activation.
14. Check `borgbackup-job-hetzner.service` (running 2h8m, 189.6G read) and its pool/hetzner state; do not kill unless owner asks.
15. Check whether `post-crash-calm-gate` should be excluded from blocking `switch-to-configuration` unit starts.
16. Check whether `ai-meter` was already failing since a previous deploy and whether post-deploy battery should catch missing runtime key/config mismatch.
17. Add a post-deploy check that `ai-meter` `/health` is ok and all config-named client key files exist.
18. Add a pre-deploy/assertion check that every `services.ai-meter.clients` name has a key path that the mint writes.
19. Run `tests/test-ai-meter.nix` VM after the test additions.
20. Run the negative-leg suite for `aimeter` if adding negative cases.
21. Check `git log` for the `paperless-ai` client commit and the deploy that first carried it; confirm no other host (broadwell) needs the same key.
22. Verify the `paperless` user can read `/run/ai-meter-keys/paperless-ai.env` and paperless AI integration picks it up (restart the consumer if needed).
23. Check paperless AI suggestions actually work through the proxy (smoke call with the new key) — not done.
24. Verify the `ai-meter-keys` mirror mode is 0400 ai-meter and dir `root:ai-meter 0750` after the restart.
25. Add an assertion/test in the module that `restartTriggers` includes the mint.
26. Document in `docs/services/ai-meter.md` how to recover from a missing key without a deploy (`systemctl restart ai-meter-keys`, then `reset-failed` + `start ai-meter`).
27. Update `AGENTS.md` with the trap if it is cross-project/durable enough (currently only in runbook).
28. Check if `scripts/deploy.sh` provisioner loop should run keys mint even when a switch fails partially/after activation failure.
29. Check `deploy_restart` for `ai-meter-keys` in deploy.sh: does it use `systemctl restart`?
30. Re-read the `systemd.services.ai-meter-keys.restartTriggers` eval path to confirm it doesn't clash with upstream's option definitions on another host (broadwell uses ai-meter? check).
31. Check `ai-meter` on other hosts (broadwell) for missing client key paths after deploy.
32. Add the `cmp`/diffutils fix to any pinned module tests/snapshots if they hash runtime inputs.
33. Check the runbook line 55/56 mentions of `ai-meter-keys` for accuracy after `restartTriggers`.
34. Check shellcheck of the rendered script after adding diffutils (writeShellApplication builds it); run `nix build` of the module's script derivation.
35. Evaluate `nixosConfigurations.broadwell` (and kaby) with the module change to ensure no eval break.
36. Check `git diff` of the auto-committed files against my edits (the daemon may have split them; confirm no unrelated lines).
37. Ask owner whether the concurrent 08:01 switch should be allowed to finish or be stopped if stuck past calm-gate max-wait (~09:01).
38. Ask owner whether to deploy this session's change once gates open or wait for the other session.
39. Check whether the 08:41 deploy log is from another agent and whether it includes our commit (do not duplicate).
40. Add a test that `ai-meter-keys` unit has `RemainAfterExit=true` and still re-runs via restartTriggers (document the contract).
41. Consider setting `X-Restart-Triggers` on `ai-meter.service` for `ai-meter-config` template already done by sops; verify.
42. Check `ai-meter-keys` service's `After`/`Requires` ordering ensures keys restarts before ai-meter during switch (verify with `systemd-analyze`/unit text).
43. Review whether `runtimeMint`'s `install` of config mirror should be ordered before daemon start on boot; boot works since dependency.
44. Check other clients named in `configuration.nix` have keys present in `/run/ai-meter-keys/config` (compare config to dir; likely all except paperless-ai was missing).
45. Keep a record in TODO_LIST/domain library if this trap merits a durable checklist row.
46. Check `docs/services/ai-meter.md` dprint formatting of the new bullet if formatter gates run (long line, but existing bullets are long single lines).
47. Check whether `/run/secrets/rendered/ai-meter-config` references any other missing key file (`grep key_file` under sudo) — only paperless-ai surfaced, but assert all exist.
48. Add an alert/Gatus check for `ai-meter` start-limit or missing key? `/health` already.
49. Confirm profile `system-1102-link` is not a broken half-switch; if it is, complete/repair from its owner.
50. Run `nix flake check --no-build` on our module change (or targeted checks) once the tree is quiescent.

### g) QUESTIONS I CANNOT FIGURE OUT MYSELF (up to 3)

1. The `08:01` `switch-to-configuration` from another session is still running (blocked on `post-crash-calm-gate`, which waits for a 60-min window without a memory-guard trip and its max-wait is 60 min from 08:01:33). Should I let it run to completion, or stop/ignore it?
2. Profile `system-1102-link` (`rbfris…`) and `/run/current-system` (`nk1cn…`) currently point at different store paths (and the 08:14 deploy failed with "switch-to-configuration.service was already loaded"). Is that in-flight state from another session that I must leave alone, or do you want me to anchor/repair it after the switch settles?
3. Do you want me to deploy this tree fix (`056a1c7a1`, `8302e7832`) once gates open, or leave deployment to the other session/next planned deploy?
