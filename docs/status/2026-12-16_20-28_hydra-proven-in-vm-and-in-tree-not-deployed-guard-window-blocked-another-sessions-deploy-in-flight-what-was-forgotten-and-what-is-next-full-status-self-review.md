# Hydra is built, proven in a VM and in the tree, not deployed: the deploy waits on the guard window while another session's deploy is in flight; what was forgotten, what went wrong and what is next (full status + self-review)

**Date:** 2026-12-16 20:28 CET (`date` CLI). **Session window:** 2026-12-14 21:50 (after the research report) to 2026-12-16 20:28, with pauses; the session was cut twice for length and resumed from a checkpoint each time.
**Task:** "Having my own Hydra (NixOS/hydra) integrated with all my projects and Forgejo and co would make a lot of sense. Ideas? Break it down, execute and verify one step at a time." Follow-ups of the owner: "do", "Write it!", "resume", "Is it time to turn this wt HEAD into a PR?", "Keep going until everything works", and this report request.
**Scope of this report:** only this session's own run (one module, one VM test, one research record, the port, the wait for a deploy window). Nothing else was researched.
**Tree state:** the auto-commit daemon committed the port as `0bf6be5fa` (20 files, 1781 insertions, 4 deletions), the CHANGELOG entry as `b940eb7d7` and its one-word correction in a later daemon commit, and the 17:25 status report as `3df90fb55`. This session committed nothing itself; every one of those messages is the daemon's heuristic one. Nothing is pushed.
**Deploy state at 20:28:** **not deployed by this session.** Generation 1063 is still running (`/run/current-system` equals `system-1063-link`), `https://hydra.home.lan` answers 404, ports 8121, 8122 and 50051 are closed. **Another session started a deploy at 20:24:17** (`/var/log/systemnix-deploys/2026-12-16_20-24-17.log`, inside section 11 at 20:27); master carries the Hydra commit, so that deploy, if it completes, brings Hydra live without this session.
**Owner instruction at report time:** "THEN WAIT FOR INSTRUCTIONS". Nothing is started after this file.
**Supersedes:** the deploy and next-step sections of `docs/status/2026-12-16_17-25_hydra-built-proven-in-vm-in-tree-deploy-waits-for-the-guard-window-full-status-self-review.md` (same session, 17:25); its proof tables stand.

## Verdict in five lines

1. **The feature works in a virtual machine, end to end:** two pushes reach Forgejo, the webhook wakes the evaluator, two evaluations record their jobs, the local builder builds both, and Forgejo receives a `pending` and then a `success` commit status for each revision (`checks.x86_64-linux.hydra`, seven sections, 61 seconds on the final tree).
2. **The tree is green:** the evo-x2 toplevel evaluates with the module on every tree this session built (five different derivations, section a), three negative legs fail the eval as intended, their control stays green, 24 repository gates pass.
3. **It is not live, and the delay is not the change:** the deploy battery refuses for 60 minutes after every memory-guard trip, and the box tripped 14 times in the hour before this report (load 172, IO pressure 77 %). Three attempts by other sessions today were refused or failed before the switch; a fourth is running now.
4. **This session's own failures are of efficiency and bookkeeping:** 37 VM test builds for one green test, the formatter run at the end instead of the start (one more full chain), a wrong count in the CHANGELOG, and two index rows that were never written (section d).
5. **Open and honest:** the first OIDC sign-in and the two real jobsets are unproven anywhere, and a statement made to the owner at about 19:30 was wrong (a background check that I said would report a quiet hour died with the turn; section d9).

## a) Fully done (each line says how it was verified)

| # | What | How verified |
| --- | --- | --- |
| a1 | Module `services.hydra-ci` (`modules/nixos/services/hydra.nix`, `_hydra-scripts.nix`, `_hydra-ops.nix`): patched Hydra on ports 8121, 8122 and 50051; two Forgejo tokens minted on the host (read for the evaluator, write for statuses and webhooks); host-generated secrets; a provisioner for project, jobsets, webhooks and the owner's admin role; a nightly database dump; two Gatus checks; a textfile collector; registry entry, DNS name, dashboard tile | evo-x2 toplevel eval rc 0 on five trees: first worktree `mr6fm01l…` and `99px802r…`, rebased `j52bc3pp…`, rebased and formatted `q2xls8mmn…`, ported `bfk2ls6q…` (`/nix/store/bfk2ls6q0v8rhfyrfmziqb34w13clmry-…drv`), master `8b52995fb` `ac3gs54q…` |
| a2 | Carry-patch `pkgs/hydra-require-nbf.patch` (Pocket ID's ID tokens carry no `nbf`, the pinned Hydra requires it; upstream NixOS/hydra#2118 landed after the pinned revision) | the patched derivation `hydra-0-unstable-2026-12-03` built inside the VM closure; the lift condition is written in the patch file and the runbook |
| a3 | VM test `checks.x86_64-linux.hydra` (`tests/test-hydra.nix`), seven sections | `nix build .#checks.x86_64-linux.hydra` rc 0 on the first worktree (run 35) and on the formatted rebased worktree (run 37, output `4594009wn59w…`; the formatted tree resolved to the same output path as the unformatted one, so the earlier proof carried over byte for byte) |
| a4 | Negative legs, group `hydra` (a native OIDC client behind a `protected` vHost; the DNS name dropped from `dns-local.nix`; the IO-tier census entry of the backup-dir unit removed) and the control group `hydra-control` | `CASES=hydra bash scripts/negative-test-lints.sh`: 3 passed, 0 failed; `CASES=hydra-control`: 1 passed, on the final tree (`~/.cache/hydra/logs/final-legs.log`, `final-control.log`) |
| a5 | 24 repository gates on the final tree (doc-counts, features-drift, research-index, registry-matrix-drift, integration-manifest-shape, integration-registry, systemnix-lint, statix, module-shape-lint, textfile-emission-lint, port-uniqueness, stray-unit-audit, harden-lifecycle, dead-guard-lint, caddy-auth-patterns, gatus-config-parse, gatus-pattern-lint, sed-delimiter, journal-glob-lint, prom-tmp-janitor, lib-helpers, with-pkgs-lint, tmp-cleaner-audit, signoz-query-lint) | `nix build --keep-going` of all 24, rc 0 (`~/.cache/hydra/logs/final-gates.log`) |
| a6 | Documentation stamps: README (174 modules, 360 Gatus endpoints), FEATURES (module and package counts, one Hydra row marked PARTIALLY DONE, not deployed), the regenerated service matrix row, the research index row, five domain-language terms | the four count gates among a5 |
| a7 | The job expression on this host, outside the VM, for every variant (`auto`, `checks`, `only`, `hydraJobs`, `hosts`, and the failure text for a name that is not a job) | `nix-eval-jobs` over a research fixture, about one minute per pass (`~/.cache/hydra-research/exp/kind-*.out`, `only.out`) |
| a8 | Style: the pinned treefmt on every Nix file of the change (it rewrote four of ten files), dprint on the two new Markdown files | `nix fmt -- <10 files> --fail-on-change`, then the complete chain again (`~/.cache/hydra/logs/final-1.log`); `dprint check` silent on both new files. The five shared Markdown files were already unformatted on master and were left alone (house rule) |
| a9 | Port into the shared tree with no foreign line touched: rebased onto master `c40ddccad` (two conflicts resolved), proven, then applied three-way onto `0a51ac76b`; the new files were tracked in the same command | `git status --short` empty before the port; `git apply --3way` clean; `git show --stat 0bf6be5fa` lists exactly the 20 files |
| a10 | Runbook `docs/services/hydra.md` (units, secrets table, storage, monitoring, twelve traps, verify by hand, rollback), research record `docs/research/2026-12-15_hydra-for-the-fleet-evaluation-path-and-design.md`, CHANGELOG entry, a status report at 17:25, this report | gates of a5 for the indexed files; `git log` for the commits |
| a11 | Deploy readiness read on the live host (read-only): the system CA bundle trusts `forgejo.home.lan` (issuer `dnsblockd-CA`, `Verify return code: 0` with `/etc/ssl/certs/ca-certificates.crt`, the file the evaluator's git is configured with); `/var/lib/hydra` does not exist yet; the three ports are free; the Gatus checks carry no metric pattern, so the metric-presence gate is not touched; `sudo -n` works from this agent shell, also from a background job | the probes of this session, 17:15 to 19:05 |
| a12 | A verification script for after the deploy: anchor reads (profile and boot entry), unit states with restart counts, listeners, three HTTP probes, DNS, database counts, the `hydra_` metrics, Gatus tables | `~/.cache/hydra/verify-live.sh`, `bash -n` clean; not run yet (nothing to verify) |

## b) Partially done

| # | What exists | What is missing |
| --- | --- | --- |
| b1 | Everything for the deploy is prepared: a clean worktree at master `8b52995fb` (`~/.cache/hydra/wt-deploy`, that commit evaluated green at 19:01), a script that waits for a quiet hour and fires once | The deploy itself. Blocked by the guard window (c1); master has moved on since `8b52995fb` and that newer master is not evaluated by this session |
| b2 | The deploy blocks in `scripts/deploy.sh` (the provisioner loop and the restart block for the token unit) | Their first run on the real host; proven only in the VM's equivalent path |
| b3 | The documentation set | `docs/status/README.md` has no block for either Hydra report (0 matches for "hydra"), `AGENTS.md` has no routing row for the Hydra runbook, FEATURES still says "not yet deployed", CHANGELOG says "deploy pending at authoring" |
| b4 | The negative legs | They pass on the final tree; they are not part of any nightly run's proof for this change beyond the harness's own selection |
| b5 | The store and scratch state | Four worktrees under `~/.cache/hydra/` (`wt`, `wt2`, `wt3`, `wt-deploy`), scratch directories under `~/.cache/hydra-research/exp/`, garbage-collector roots under `~/.cache/hydra-research/exp/gcroots-check` are not cleaned up (the deploy worktree is still needed) |

## c) Not started

- **c1. The deploy.** Entry rule of the battery: no guard trip in the last 60 minutes. Timeline of today's attempts by other sessions: 17:23 refused after 1 s (exit 12, guard window); 17:30 aborted after 255 s (exit 1: guard window, the evo-x2 evaluation of the shared working tree failed, the tree changed during section 11, and the sops gate refused on `forgejo-runner-broadwell.yaml`; the gate gained its per-host skip in `0129983a7` afterwards); 20:24 running at the time of this report, past the entry gates. Trips in the hour before 20:27: 14, the last at 20:26:32.
- **c2. The first sign-in.** Pocket ID must issue an ID token to the patched Hydra; the owner's passkey does that. `hydra-provision` then grants the account the admin role on its next 15-minute run.
- **c3. The two real jobsets on evo-x2.** `systemnix-lint` builds four checks; `deadnix` is among them and will be red until `tests/test-broadwell-runner.nix` (another session's file, lines 59 to 61) loses three unused bindings. `systemnix-hosts` evaluates the toplevels of kaby and broadwell inside Hydra; a `github:`-typed input that is private or absent fails there.
- **c4. A PR.** The owner's call; the work is on master through the daemon's commits, there is no branch to open a PR from.
- **c5. Queue rows.** The follow-ups in f are recorded here and deliberately not minted into `TODO_LIST.md`: the intake control asks a session to close as many rows as it mints, and most of these are rulings.

## d) What I forgot, what went wrong (blunt)

1. **I forgot the index and the routing.** Two reports were written and neither was entered in `docs/status/README.md`; `AGENTS.md` has no row that sends a session working on Hydra to its runbook. The research index got its row (a gate enforces that one); nothing enforces the other two, and I did not look.
2. **A wrong number in the CHANGELOG.** The entry said the lint jobset builds "five lint checks"; the list has four. Found by accident while writing the 17:25 report, corrected in the working tree (the daemon committed the correction).
3. **The formatter came last.** I ran the whole proof chain, then the pinned formatter, which rewrote four of my ten Nix files, and the chain had to run again (11 minutes, cheap by luck because the VM closure resolved to the same output path). The formatter belongs before the first proof.
4. **37 VM test builds for one green test.** The job expression was never evaluated on this host before it went into the VM (two bugs in it), and the test script's own mistakes cost a run each: a fixture whose two commits produced one derivation, `cat` in a sandbox without PATH, a wait on status code 2 (success is 0), a query on a column `builds` does not have, a loop over what is a dict, a step header swallowed by an edit, a status read before the notifier had posted. Under the storm a run took 15 to 50 minutes.
5. **Diagnostics that failed before the evidence.** Three runs printed nothing because the diagnostic SQL itself errored. A diagnostic must never be able to stop the run.
6. **The session was cut twice for length**, and the second cut lost an hour of waiting: the window check I had started was still running when I came back, but no deploy could have been fired safely.
7. **My tooling errors:** an `rm -rf` refused by the guard (a fresh `mktemp -d` was the answer), a poller that died when another session's deploy dropped the user bus, an edit by line number that removed the wrong range, a host-side check that read `buildstatus = 2` as success, four failed one-liners against the pinned nixpkgs source while looking for one module (the input's node name is `nixpkgs_2`, and the lookup was not worth the time).
8. **An unsafe waiting design, corrected.** I first armed a job that would have fired the deploy unattended once a quiet hour opened. A deploy must not run outside a held turn (a killed client leaves an unanchored switch, the 2026-12-13 lesson), so I killed it and replaced it with a check that only reports.
9. **A wrong statement to the owner.** I then wrote that a background check "reports when an hour passes without a trip". At 20:27 the session has no background job left: it died with the turn, exactly as AGENTS.md says. I had that rule in front of me and trusted one counter-observation instead. No deploy fired and nothing was harmed; the owner was told something that did not happen.
10. **A full nix log is not always full:** after a failure, `nix log` of the test's output path printed only the tail; the derivation's log is the complete one.
11. **Three gates are red on master for files of other sessions** (at 16:41 on base `c40ddccad`; not re-run since): `deadnix` on `tests/test-broadwell-runner.nix`, `nix-import-lint` on two sops secret references (`netbird-rpi3.yaml`; `forgejo-runner-broadwell.yaml`, which has since landed, so that finding is probably gone), `prom-escape-census` on a sed expression in the `system-health-metrics` probe. Left alone and not re-queued.

## e) What we should improve

- **Prove a job expression on the host first.** `nix-eval-jobs` over the expression with a store path of a fixture answers every expression-level question in a minute; the VM is for daemons, sandboxes and the forge. This belongs in the flake checks (f22).
- **Order of work for a new module:** write, format with the pinned formatter, parse, host-side checks, eval, VM, legs, gates, docs, report, index rows. Formatting last doubles the proof.
- **A test script is code: compile it before each launch, and print the step list.** The embedded Python is syntax-checked by one helper under `~/.cache/hydra/`; a swallowed header would have been caught by reading the step list of any run log.
- **Diagnostics in a VM test run through `machine.execute` and never fail the run.**
- **Probe inside the target's namespace by hand, early** (`nsenter -t <pid> -m -p`, then the daemon's own command): it found the config-include defect in one run where the journal had nothing. Never while the daemon is fetching the same input.
- **Read every gauge against the query that fills it.** The failed-builds gauge read a plausible 0 forever; no test would have seen it.
- **A "report lands" checklist:** file, `docs/status/README.md` block, CHANGELOG, FEATURES row, runbook, `AGENTS.md` routing row, domain-language terms, queue rows or the recorded reason for none.
- **A deploy window is a host condition, not a session one:** the trip-free hour should be waited for by something that outlives a turn (a user timer that only notifies), or the owner decides on the override (g1).

## f) Next, in order ("owner" marks a step this session cannot do)

**Deploy and first live proof**

1. Let the 20:24 deploy finish; read its log for `deploy exited code=` and the `PASS: N FAIL: M` summary line (a log without the summary is not a deploy).
2. If it completed: run `bash ~/.cache/hydra/verify-live.sh` (anchor, units, vHost, webhook, database, metrics after five minutes); if it failed or was refused: deploy master from a clean worktree in a held turn once a trip-free hour exists.
3. Owner: sign in at `https://hydra.home.lan` with the passkey; wait for `hydra-provision` (15 minutes) or start it; confirm the admin role in the UI.
4. Read the first evaluations of `systemnix-lint` and `systemnix-hosts` in the UI and the API; record every failure with its message.
5. Confirm the commit statuses on the Forgejo mirror of SystemNix (`Hydra <job>`, pending then success or failure).
6. Confirm one webhook entry on `lars/SystemNix` in Forgejo (push events, Hydra's URL, a secret set).
7. Confirm `hydra.home.lan` resolves from another host and the dashboard tile links and shows its status.
8. Confirm both Gatus checks are green and in the alert route.
9. Watch the first `hydra-backup` (02:50): a dump under `/mnt/pool/backups/hydra`, 14-day retention, and whether that directory is in a restic or Borg set.
10. Read which units the activation restarted that others use (the nix daemon, Forgejo, Caddy) and write it into the runbook's first-deploy note.

**Documentation to close**

11. `docs/status/README.md`: a block for this report (done with it) and a pointer to the 17:25 report.
12. `AGENTS.md`: one routing row, "Working on Hydra, jobsets, commit statuses → `docs/services/hydra.md`" (the table is padded; the row needs the formatter's alignment, on a copy first).
13. FEATURES: the Hydra row to DONE once live, with the generation; CHANGELOG: "live since generation N".
14. `docs/todo/services.md`: one library row for the decisions below, with a `**Source:**` pointer to this report.
15. Runbook: the measured numbers of the first real evaluations (duration, memory) and the first failure classes.

**Rulings (owner)**

16. Binary cache: should Hydra's builds become a substituter for kaby, broadwell and evo-x2 (a signing key, `substituters` on every host), or stay CI-only?
17. Next repositories: which mirrors join after SystemNix, in which order (one `jobsets` entry each, nothing in the repository)?
18. A read-only GitHub token for the evaluator, if a jobset needs a private `github:`-typed input.
19. Live build logs in the browser: a WebSocket listener behind the vHost, or the plain-text fallback as it is now.
20. Whether a red `systemnix-lint` build may stay red until its owner fixes the file, or the lint leaves the jobset meanwhile.

**Robustness**

21. Watch whether a Hydra evaluation of SystemNix inside an IO storm trips the memory guard more often; if it does, give the evaluator a pressure gate like llama-chat's, or add it to the guard's pause patterns.
22. `keep-outputs = true` and `hydra-update-gc-roots`: read the store size after a week and confirm the nightly GC still bounds it.
23. A flake check that runs the job expression through `nix-eval-jobs` over a fixture (the host-side harness of a7, about one minute).
24. A check that compiles the embedded Python of every VM test's `testScript` before the VM is built.
25. A notify-only helper for "the trip-free hour is open" (`deploy-when-quiescent.sh --wait-window` or a user timer), so no session holds a turn for an hour.
26. Decide the fetch-probe step in `tests/test-hydra.nix` (it shares the evaluator's cached clone): remove it or keep it as a tripwire.
27. The three foreign red gates of d11: their owners' rows, not this session's.

**Hygiene**

28. After the deploy: `git worktree remove` for `~/.cache/hydra/wt-deploy`; now: `wt`, `wt2`, `wt3`.
29. Scratch under `~/.cache/hydra-research/exp/` (`plain.*`, `mk.*`) and the roots under `gcroots-check`.
30. The Hydra and VM closures stay in the store until nothing references them; several GiB.

## g) Three questions this session cannot answer itself

1. **The deploy window.** No trip-free hour has opened since 17:08. Shall I deploy through the pressure gate (`DEPLOY_FORCE_PRESSURE=2`, an activation inside an IO storm), or do you run the deploy yourself when you judge the box calm enough, or do we simply wait for the 20:24 deploy of the other session to finish?
2. **Which repositories join after SystemNix, and in which order?** "All my projects" is the goal; the queue-friendly form is a list of mirror names, in the order you want their first build.
3. **Binary cache, yes or no?** It is the difference between "Hydra proves every repository builds" and "every host downloads what Hydra built" (a signing key and a substituter setting on each host).

## Evidence

- Logs under `~/.cache/hydra/logs/`: `final-1.log` (with `final-eval.log`, `final-vm.log`, `final-legs.log`, `final-control.log`, `final-gates.log`), one `vmtest-N*.log` per VM run (runs 1 to 37, 60 files), `eval-*.log` and `eval-unit-*.log`, `gates-2.log`, `gates-3.log`, `fmt.log`, `wait-and-deploy.log`.
- Worktrees: `~/.cache/hydra/wt` (base `107f476c2`, first proof), `wt2` (master `c40ddccad` plus the change, formatted, final proof), `wt3` (tree object `b7afeb12b`, master `0a51ac76b` plus the port), `wt-deploy` (master `8b52995fb`, evaluated green at 19:01).
- Deploy logs of today's attempts: `/var/log/systemnix-deploys/2026-12-16_17-23-09.log`, `…_17-30-51.log`, `…_20-24-17.log`.
- Research: `~/.cache/hydra-research/` (pinned upstream sources, the experiment harness `exp/run.sh`, the expression checks `exp/kind-*.out`).

## Self-check against the house rules

- No commit, no push, no amend by this session; the daemon's commits were read with `git show --stat`.
- No secret value in any file, log or command line; Hydra's secrets are generated on the host, and the VM's throwaway tokens exist only in the VM.
- Nothing deployed; no `systemctl` mutation; no process killed by pattern; the one `rm -rf` was refused by the guard and replaced by a fresh directory; no foreign file edited (the three red gates are reported).
- Every number above was read again before this report: `date`, `readlink /run/current-system`, the newest `system-N-link`, the newest deploy log, `ss`, the journal trip count, the log files, `git log`.
- One statement to the owner was wrong and is corrected in d9.
