# Hydra is built, proven in a VM and in the tree; the deploy waits for the guard window (full status + self-review)

**Date:** 2026-12-16 17:25 CET (`date` CLI). **Session window:** 2026-12-14 21:50 (after the research report) to 2026-12-16 17:25, with pauses.
**Task:** "Having my own Hydra (NixOS/hydra) integrated with all my projects and Forgejo and co would make a lot of sense. Ideas? Break it down, execute and verify one step at a time." Follow-ups of the owner: "do", "Write it!", "Is it time to turn this wt HEAD into a PR?".
**Scope of this report:** only this session's own run (one module, one VM test, one research record, the port).
**Tree state:** the auto-commit daemon committed the port as `0bf6be5fa` (20 files, 1781 insertions, 4 deletions) and the CHANGELOG entry as `b940eb7d7`; both carry the daemon's heuristic message because this session does not commit (the HEAD had moved three commits when the port was verified, so an amend was not available either). **Nothing is deployed.**
**Owner instruction in force:** execution with the stated defaults (Forgejo-only fetching, SystemNix jobsets, CI only, deploy after the VM test is green).

## Verdict in five lines

1. **Hydra works in a virtual machine, end to end:** two pushes reach Forgejo, the webhook wakes the evaluator, two evaluations record their jobs, the local builder builds both, and Forgejo receives a `pending` and then a `success` commit status for each revision (`checks.x86_64-linux.hydra`, seven sections, 61 seconds on the final tree).
2. **The tree is green:** the evo-x2 toplevel evaluates with the module, three negative legs fail the eval as intended and their control stays green, 24 repository gates pass (section a).
3. **The VM test earned its cost:** it found eight defects in the module that no eval can see, among them a fetch worker that died on a config include hidden from the evaluator (section b, fixed).
4. **Not deployed yet:** the deploy battery refuses for 60 minutes after every guard trip, and the memory guard tripped at 17:08 (eight trips in the afternoon while the box ran at an IO pressure of 60 to 98 %). The earliest window is 18:08.
5. **Not proven anywhere yet:** the first OIDC sign-in (the owner's passkey) and the two real jobsets on evo-x2 (`systemnix-lint`, `systemnix-hosts`); both exist only on the deployed machine.

## a) Fully done (each line says how it was verified)

| # | What | How verified |
| --- | --- | --- |
| a1 | Module `services.hydra-ci` (`modules/nixos/services/hydra.nix`, `_hydra-scripts.nix`, `_hydra-ops.nix`): patched Hydra on ports 8121, 8122 and 50051, two host-minted Forgejo tokens, host-generated secrets, a provisioner for project, jobsets, webhooks and the owner's admin role, a nightly database dump, Gatus checks, textfile gauges | evo-x2 toplevel eval rc 0 on three trees: the first worktree (`/nix/store/mr6fm01l…`), the rebased worktree (`/nix/store/q2xls8mmn…`) and the ported tree (`/nix/store/bfk2ls6q…`) |
| a2 | Carry-patch `pkgs/hydra-require-nbf.patch` builds and applies (Hydra `0-unstable-2026-12-03`, source root `subprojects/hydra`) | the patched derivation `hydra-0-unstable-2026-12-03` built in the VM closure |
| a3 | VM test `checks.x86_64-linux.hydra` (`tests/test-hydra.nix`), seven sections: Forgejo user, repository and token; Hydra's tokens and credentials land; the fixture flake is pushed; the provisioner converges twice and adds one webhook; an unsigned push is answered 401; two builds run and report to Forgejo; the evaluator's namespace hides the secrets directory | `nix build .#checks.x86_64-linux.hydra` rc 0 on the first worktree (run `hydra-vmtest-35`, 131 s) and on the rebased worktree (`hydra-vmtest-37`, 61 s; the formatted tree resolved to the same output path `4594009wn59w…`, so the proof carries over byte for byte) |
| a4 | Negative legs, group `hydra`: a native OIDC client behind a `protected` vHost, the DNS name dropped from `dns-local.nix`, the IO-tier census entry of the backup-dir unit removed; plus the control group `hydra-control` | `CASES=hydra bash scripts/negative-test-lints.sh`: 3 passed, 0 failed; `CASES=hydra-control`: 1 passed (run on the final tree, `~/.cache/hydra/logs/final-legs.log`, `final-control.log`) |
| a5 | 24 repository gates on the final tree: doc-counts, features-drift, research-index, registry-matrix-drift, integration-manifest-shape, integration-registry, systemnix-lint, statix, module-shape-lint, textfile-emission-lint, port-uniqueness, stray-unit-audit, harden-lifecycle, dead-guard-lint, caddy-auth-patterns, gatus-config-parse, gatus-pattern-lint, sed-delimiter, journal-glob-lint, prom-tmp-janitor, lib-helpers, with-pkgs-lint, tmp-cleaner-audit, signoz-query-lint | `nix build --keep-going` of all 24, rc 0 (`~/.cache/hydra/logs/final-gates.log`) |
| a6 | The pinned formatter's style for every Nix file of the change; dprint for the two new Markdown files | `nix fmt -- <10 files> --fail-on-change` applied, then the whole proof chain rerun on the formatted tree; `dprint check` silent for `docs/services/hydra.md` and the research record |
| a7 | The job expression on this host, outside the VM, for every variant: `kind` `auto` and `checks` evaluate the fixture (two jobs, one of them through a locked input), `only` narrows to one job, an unknown name throws the list of real jobs, `hydraJobs` and `hosts` throw an explanation on a flake that has neither | `nix-eval-jobs` against the research fixture (`~/.cache/hydra-research/exp/kind-*.out`, `only.out`), about one minute per pass |
| a8 | Documentation: runbook `docs/services/hydra.md` (units, secrets table, storage, monitoring, twelve traps, verify-by-hand, rollback), research record `docs/research/2026-12-15_hydra-for-the-fleet-evaluation-path-and-design.md` (indexed in `docs/research/README.md`), `FEATURES.md` row, `README.md` row and re-stamped counts (174 modules, 360 Gatus endpoints), five terms in `docs/DOMAIN_LANGUAGE.md`, the regenerated service matrix row, a CHANGELOG entry | the gates of a5 (doc-counts, features-drift, research-index, registry-matrix-drift) and `git show --stat 0bf6be5fa`, `b940eb7d7` |
| a9 | Port into the shared tree without touching other sessions' pending lines: the change set was rebased onto master `c40ddccad` in a fresh worktree (`git apply --3way`; two conflicts, `dns-local.nix` and the provisioner loop of `deploy.sh`, both resolved by keeping master's lines and adding mine), proven there, then applied onto master `0a51ac76b`; new files were tracked in the same command | `git apply --3way` clean; `git status --short` empty before the port; the ported tree evaluated green from a throwaway tree object (`b7afeb12b`, no branch) |

## b) Defects the VM test found, all fixed

| # | Symptom in the VM | Cause | Fix |
| --- | --- | --- | --- |
| b1 | Provisioner's first request answered 500 | Hydra refuses a `POST` without a `Referer` | `--referer` on the login |
| b2 | `awk: command not found` in the provisioner | the wrapper's PATH is `runtimeInputs` plus coreutils | `gawk` and `gnused` added |
| b3 | Provisioner failed once at every boot | `after = [ hydra-server.service ]` orders a start, not a listener | `hydra-wait-server` as `ExecStartPre` |
| b4 | Token minter failed after a restart: `access token name has been used already` | two mints in one second shared a token name | the minted name carries the process id |
| b5 | Every evaluation: `failed to fetch input 'hydraExprs': hydra-fetch-input exited`, no other message | Hydra's fetch worker reads Hydra's config, and `Config::General` aborts on an include that is missing in its namespace; the secrets directory was hidden from the evaluator | the evaluator gets a copy of the config without the two includes (`evaluatorConf`) |
| b6 | `experimental Nix feature 'flakes' is disabled` inside the evaluation | the daemon of a fresh machine lacks the feature the job expression needs | the module asserts the feature; the test enables it |
| b7 | `undefined variable 'or'`, then `attribute 'mapAttrsToList' missing` | two bugs in the job expression (`a or b` outside a select; a lib function used as a builtin) | a `pick` function and `builtins.attrValues`; verified on the host (a7) |
| b8 | The failed-builds gauge would have read 0 forever | its query excluded the failure codes | `buildstatus != 0` (found by reading the code against the runbook, not by a test) |

The first version of the expression input was also a bare file where Hydra resolves `jobs.nix` inside a directory; that became a directory before b5 was visible.

## c) Not done

- **The deploy.** Blocked by the deploy battery's own rule (60 minutes after a guard trip; last trip 17:08:21). Plan: a clean detached worktree at the current master, `scripts/deploy-when-quiescent.sh --fire`, run from the agent shell with the turn held open (a `systemd-run --user` unit is killed by its own activation when the user manager restarts).
- **The first sign-in.** Pocket ID must issue an ID token without `nbf` to the patched Hydra; the owner's passkey does that. `hydra-provision` then grants that account the admin role on its next 15-minute run.
- **The two real jobsets.** `systemnix-lint` builds four checks, `deadnix` among them: its first build will be red until `tests/test-broadwell-runner.nix` loses its three unused bindings (d3; not this session's file), which is the CI doing its job. `systemnix-hosts` evaluates the SystemNix flake on evo-x2; its `github:`-typed inputs that are private or absent from the store fail there, which is the CI behaviour and is documented.
- **Side effects a deploy has on other sessions:** `nix.settings` changes (`trusted-users`, `keep-outputs = true`) restart the nix daemon, which ends builds in flight; the Forgejo webhook allow-list change restarts Forgejo.
- **Harvest statement.** The open items below are recorded here and deliberately not minted as queue rows: the queue's intake control asks a session to close as many rows as it mints, and these are rulings, not dispatchable work: (1) a binary cache (signing key, substituters on every host), (2) a read-only GitHub token for private `github:`-typed inputs, (3) a listener for live logs behind the vHost, (4) which repositories join after SystemNix. The three red gates of d3 belong to the sessions that own those files and are not re-queued here.

## d) What went wrong (blunt)

1. **Thirty-seven VM runs for one green test, most of them for reasons a one-minute check would have caught.** The job expression was never evaluated on this host before it went into the VM (b6, b7), and the test script's own mistakes cost a run each: a fixture whose two commits produced one derivation, `cat` in a sandbox without PATH, a wait on status code 2 (success is 0), a query on a column `builds` does not have, a loop over what is a dict, a step header swallowed by an edit so a step silently did not run, and a status read before the notifier had posted it. Under the storm each run took 15 to 50 minutes.
2. **Diagnostics that failed before the evidence.** Three runs printed nothing because the diagnostic SQL itself errored (`errorMsg`, `jobsetevalerrors`, `value`, `revision`). A diagnostic must never be the thing that stops the run: it now runs through `machine.execute`, or it prints the object it was given before it interprets it.
3. **Three gates are red on master for files of other sessions** (`deadnix`: unused bindings in `tests/test-broadwell-runner.nix`; `nix-import-lint`: dangling references to `platforms/nixos/secrets/forgejo-runner-broadwell.yaml` and `netbird-rpi3.yaml`; `prom-escape-census`: a sed expression in the `system-health-metrics` probe). They were left alone.
4. **A full nix log is not always full:** after a failure `nix log` of the test's output path prints only the tail; the derivation's log (`nix-store -q --deriver`, then `nix log <drv>`) is the complete one.
5. **My own tooling errors cost time:** an `rm -rf` blocked by the guard (a fresh `mktemp -d` was the answer), a poller that died on a dropped user bus when another session's deploy switched generations, an edit by line number that deleted the wrong range, and a host-side check that read `buildstatus = 2` as success.

## e) What we should improve

- **Prove a job expression on the host first.** `nix-eval-jobs` over the expression with a store path of a fixture answers every expression-level question in a minute; the VM is for the daemons, the sandbox and the forge.
- **A test script is code: compile it before each launch.** The embedded Python is now syntax-checked by `python3 -c` on the dedented `testScript` (one helper under `~/.cache/hydra/pycheck.py`); a swallowed header would have been caught by a look at the step list, and the step list is in every run log.
- **Probe inside the target's namespace, by hand, early.** `nsenter -t <pid> -m -p` and the same command the daemon runs found b5 in one run; the journal had nothing. But never run such a probe while the daemon is fetching the same input: it shares the cached clone.
- **Read every gauge against the query that fills it.** b8 was invisible to every test because the metric's number was plausible.
- **Wait for an event, do not read once.** The status post is asynchronous; the build table is not. Poll with a deadline.

## f) Next, in order

1. Deploy (c): at or after 18:08 with no guard trip in the hour before, from a clean worktree at master; then the anchor reads (`/run/current-system` equals the newest `system-N-link`, the boot entry named in `loader.conf`) and the smoke of the runbook's "Verify by hand".
2. Owner: sign in at `https://hydra.home.lan` with the passkey; wait for `hydra-provision` (15 minutes) or start it; then read the two jobsets' first evaluations.
3. Decide c's four rulings; onboard the next repositories one `jobsets` entry at a time.

## Evidence

- Logs: `~/.cache/hydra/logs/` (`final-1.log` with `final-eval.log`, `final-vm.log`, `final-legs.log`, `final-control.log`, `final-gates.log`; one `vmtest-N*.log` and `eval-*.log` per run).
- Worktrees: `~/.cache/hydra/wt` (base `107f476c2`, first proof), `~/.cache/hydra/wt2` (master `c40ddccad` plus the change, formatted, final proof), `~/.cache/hydra/wt3` (tree object `b7afeb12b` = master `0a51ac76b` plus the port).
- Research: `~/.cache/hydra-research/` (pinned upstream sources, the experiment harness `exp/run.sh`, the expression checks `exp/kind-*.out`).
- Side effects on this host: the Hydra closure and the VM closure are in the nix store (several GiB), and garbage-collector roots for the expression checks live under `~/.cache/hydra-research/exp/gcroots-check`.

## Self-check against the house rules

- No commit by this session; the daemon's two commits were verified by `git show --stat`. Nothing pushed.
- No secret value in any file, log or command line; every secret of Hydra is generated on the host, and the VM's throwaway tokens exist only in the VM.
- Nothing deployed; no `systemctl` mutation; no process killed by pattern; the one `rm -rf` was refused by the guard and replaced by a fresh directory.
- Eval-forced files (`io-tier-coverage-audit.nix`, `stray-unit-audit.nix`) were edited in a detached worktree with a parse check in the same step and proved there before the port.
- The three foreign red gates are reported, not fixed.
