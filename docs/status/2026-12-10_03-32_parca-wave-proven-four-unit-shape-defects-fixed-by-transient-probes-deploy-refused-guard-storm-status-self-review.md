# Parca wave proven from a frozen worktree, four unit-shape defects found and fixed by transient-unit probes, deploy refused by the guard-trip gate (IO storm from another session's disk copy) — status and self-review

**Scope.** Continuation of the eBPF profiling session (previous report: `docs/status/2026-12-09_19-39_ebpf-profiling-parca-in-tree-not-deployed-crush-cpu-gatus-pat-go-rust-posture-status-self-review.md`), 2026-12-09 19:58 to 2026-12-10 03:32 CET. Owner instruction for this stretch: keep going until everything works. Tree at `7151bb8a4` at 03:32. Everything is committed (the auto-commit daemon; no hand commit was made).

**Verified in this stretch, by command or artifact:**

- The evo-x2 toplevel evaluates green with every eval-time audit forced: `nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath` rc=0 at 01:08:45 on rev `68c5df2a3`, from the detached worktree `~/.cache/perf-eval/wt` (`/nix/store/vcm0nyiwx0yh1qmfl7ggywc1nkxddzqq-nixos-system-evo-x2-27.05.20261206.f13cc22.drv`). Before that the same eval failed twice on this wave's own defects (below).
- Six negative legs fire on their assertion and a comment-only control stays green: `CASES=parca bash scripts/negative-test-lints.sh` 5 of 6 PASS plus the sixth proven by the same mutation on the worktree (marker hit 1, no syntax error, 02:33); `CASES=parca-control` PASS. Logs: `~/.cache/perf-eval/neg-parca.log`, `neg-parca-control.log`, `probe/phase3.log`.
- Twelve flake checks this wave touches build: registry-matrix-drift, research-index, doc-counts, features-drift, integration-manifest-shape-selftest, integration-manifest-loader-selftest, port-registry-audit, integration-registry, hot-db-assertions, hot-db-shadow-guard-fixture, post-deploy-probe-selftest, post-deploy-service-sanity-selftest (12 of 12, rc=0, rev `e23055d11`).
- Three transient-unit probes of the real binaries under the module's own sandbox properties (scripts `~/.cache/perf-eval/probe/run{2,3}.sh`, logs beside them): every finding in section a) is read from a unit's journal, an HTTP answer or a directory listing.
- The metrics collector ran against a probe server and wrote `parca_profile_fresh{window="10m"} 1` with a live agent and `0` with the server down.
- The TODO gate is green on the harvested rows (`bash scripts/check-todo-system.sh` rc=0, "OK: TODO queue/library structure clean", no finding names the new rows or the previous report).

**Not verified, and why:**

- **The deploy.** `nix run .#deploy` at 02:44:46 was refused (exit 12) by the guard-trip-recency gate: the memory-emergency-guard had tripped 80 s earlier. From 02:51 `extra1-copy.service` (another session's disk copy from the `extra1` APFS disk to the pool) has kept IO PSI `some avg10` between 77 % and 97 % and the guard tripping every second minute. A watcher (`~/.cache/perf-eval/probe/deploy-armed.sh`) fires the deploy once the last trip is over an hour old, IO PSI is under 15 % and the tree is clean; until it fires nothing from this wave is live.
- **The live layout under `/var/lib/parca`**, the first-start census on the hot tier, steady-state cost, the Gatus checks, the alert rule and §28 against the real generation: all wait for the deploy. The probe facts stand for the binaries and the sandbox, not for the deployed paths.
- **`bucket/debuginfo` as the debuginfo location** was not seen in a probe (uploads were switched off to skip the census); the prune unit and the collector read it from the first session's trial notes.
- **`nix-import-lint` is red on the tree**: `platforms/nixos/rpi3/default.nix:346` and `:351` reference `platforms/nixos/secrets/netbird-rpi3.yaml`, which is not in the tree (NIL005). That is another session's in-flight rpi3 work, not this wave; left as found.
- **rpi3-dns and `parca.home.lan`**: still unchecked.

## a) Fully done

| Item                                                                                                                                                                                                                                                                                              | Where                                                                                                           | Evidence                                                 |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------- |
| Four unit-shape defects found and fixed before any deploy                                                                                                                                                                                                                                         | `modules/nixos/services/parca.nix`, research note §7                                                            | probes `run2.sh`, `run3.sh`                              |
| Flag-contract build-time gate: every flag passed must exist in the binary's `--help`                                                                                                                                                                                                              | `parca.nix` (`flagContract`, `system.extraDependencies`)                                                        | sandbox run of both `--help` in a `runCommand` (3 s)     |
| Server: `--storage-path=/var/lib/parca`, write-ahead log (`writeAheadLog`, on), no analytics flags, local-only debuginfo, sharing off, `IPAddressDeny=any` + `IPAddressAllow=localhost`                                                                                                           | `parca.nix`                                                                                                     | probe leg B: active, 320 `comm` names in 45 s            |
| Agent: `--analytics-opt-out`, `--telemetry-disable-panic-reporting`                                                                                                                                                                                                                               | `parca.nix`                                                                                                     | `parca-agent --help` lists both                          |
| Third Gatus check "Parca Agent" on the agent's own `/metrics` (closes the `gatus-coverage-audit` failure on port 8116 and the dead-agent blind spot)                                                                                                                                              | `parca.nix` registry entry                                                                                      | the first green-path eval failed on exactly that audit   |
| Six assertions with negative legs: sandbox (three), DynamicUser, storage path, network                                                                                                                                                                                                            | `parca.nix`, `scripts/negative-test-lints.sh` group `parca` and `parca-control`                                 | 6 of 6 plus control                                      |
| SigNoz rule "Parca Profiles Stale" on `parca_profile_fresh` (0 or absent)                                                                                                                                                                                                                         | `modules/nixos/services/_signoz-alerts.nix`                                                                     | parse OK; wired on deploy                                |
| Post-deploy §28: server `/healthz`, query API names `parca_agent`, agent `/metrics`                                                                                                                                                                                                               | `scripts/post-deploy-check.sh`, `scripts/lib/integration-manifest-loader.sh` (`PORT_PARCA`, `PORT_PARCA_AGENT`) | `bash -n`, shellcheck clean, loader selftest 5 of 5      |
| Collector: kinds `metastore` and `wal`, allocated bytes (`du -s -B1`; `du -sb` reported 2.28 GB for a 28 KB sparse metastore)                                                                                                                                                                     | `scripts/parca-metrics.sh`                                                                                      | run against the probe                                    |
| Harvest of the previous report: one queue row and four library rows                                                                                                                                                                                                                               | `TODO_LIST.md` (monitoring), `docs/todo/monitoring.md`, `docs/todo/upstream.md`                                 | TODO gate rc=0                                           |
| Living docs: CHANGELOG entry, FEATURES row (📋, deploy pending), three glossary terms, research index row, runbook rewritten around the probe facts, research note §7, README and FEATURES counts re-derived (gatus endpoints 344, 173 module files), AGENTS.md §28 and the scratch-server lesson | the files named                                                                                                 | 12 checks build, including doc-counts and research-index |
| Service Matrix regenerated (parca, 3 checks)                                                                                                                                                                                                                                                      | `docs/agents/integration-registry.md`                                                                           | `registry-matrix-drift` builds                           |

## b) Partially done

1. **The deliverable: in tree, proven, not deployed.** Everything above is one deploy away from being live; the deploy waits for a calm hour on a box that another session's disk copy keeps in an IO storm.
2. **Runbook after deploy.** `docs/services/parca.md` is written from the probes. Four lines need the deployed truth once it exists: the debuginfo path, the write-ahead log's real growth rate, the census duration on the hot tier, and the "Verify by hand" output.
3. **Docs that state "deploy pending":** the FEATURES row (📋), the CHANGELOG entry and the queue row.

## c) Not started

- Everything the previous report lists as items 6 to 30 and that no row carries: the gatus `pat()` audit, the two crush hypotheses and any upstream filing, the fleet levers (BuildFlow benchmark step, go-appkit pprof default, Rust release profiles, PGO, `GOMEMLIMIT`), Parca `scrape_configs`, the collector fixture test, the on-demand flamegraph app, the off-CPU trial.

## d) Totally fucked up

1. **The module I wrote yesterday could not have started on the host.** It passed a units-only eval and a sandbox trial of the agent, and it passed `--analytics-opt-out` to the server, which exits 1 on that flag, and no storage path, which put the metastore at `/data/metastore`. A deploy yesterday would have produced a crash-looping server and two Gatus alerts. Found only because the toplevel eval was finally run from a frozen worktree and then the real ExecStart was run in a transient unit.
2. **Three other sessions' in-flight states stopped every eval of the flake for a while** (a parse error in `nextd.nix`, then a catalog option it referenced before it existed). Each is the known "eval-forced file is a fleet-wide fuse" class. I lost about ten minutes reading a truncated trace before the tree moved on; the right move was the one I took second: wait, re-pin, re-run.
3. **My own network assertion was wrong on its first form** (`IPAddressDeny == [ "any" ]` against an option that holds one value or a list): it failed the first green-path eval with my message. Fixed with `lib.toList`; the negative leg proves the corrected form fires.
4. **The first form of the new negative leg could never fire.** Its `sed` matched the argument line AND the assertion's own string, so the mutated tree still passed; the harness reported "audit did not fire", which reads as a defect in the audit. The second form dropped the indentation and turned the mutation into a parse error. Third form: line-anchored, proven on the worktree with the harness's own expression.
5. **Probe scratch under `/var/tmp`** made the first two probes fail at step NAMESPACE (exit 226): `PrivateTmp=yes` hides `/var/tmp` too. Two wasted runs, then `/run`.
6. **The shell traps in AGENTS.md cost calls again:** a heredoc script arrived truncated, `else` on one line was rejected, `diff … | grep` under `pipefail` aborted a script before its write. Scripts are now written with the file tool and run with `bash file`.
7. **The README and FEATURES counts were stale by this wave** (gatus endpoints 343 against 344, module files 171 against 173): found by `doc-counts`, fixed. The lesson is the one in that check's message: a new Gatus check is a count change.

## e) What we should improve (self-review)

**What did you forget?** To prove a unit by running it, not by rendering it (d1). That `du -sb` reports apparent size. That a new Gatus check moves a documented count. That the assertion I write for a contract must be read against the option's type (d3).

**What is stupid that we do anyway?** A units-only eval reads as "verified". The harness reports a no-op or self-defeating mutation as "audit did not fire" when the fault is the mutation; it already detects a byte-identical no-op and could also detect "the marker string itself was rewritten".

**What could you have done better?** Run the real ExecStart in a transient unit before writing any doc about it. Write the sed legs against a copy first, every time. Stop reading a truncated trace: re-pin the worktree and re-run.

**What could you still improve?** Deploy, verify from bytes, flip the three "deploy pending" statements, then item 6 of the previous report (gatus `pat()`), which is the first real performance win this stack has already measured.

**Did you lie?** No claim below was knowingly false. Corrected in session: the first report's "sandbox trial passed" covered the agent only; the server was never run under its unit until the probes in this report.

**Scope creep?** No. Everything in this stretch serves the deploy.

**Did we remove something useful?** No. Probe scratch was trashed (`/var/tmp/parca-probe`; `/run/parca-probe` is on tmpfs and refuses `trash-put`, it vanishes with the next reboot). The detached worktree `~/.cache/perf-eval/wt` stays until the deploy is verified.

**Split brains?** The profile-type string is still spelled in three places (previous report). New: the agent's `/metrics` body pattern `parca_agent_num_cpu` sits in the Gatus check and in §28; both cite the probe.

**Ghost systems?** None new. The freshness gauge now has a rule.

**Tests?** Six legs and a control, all proven to fire or to stay green. No VM test: eBPF needs the real kernel, so the transient-unit probe is the integration test and lives outside `nix flake check` (scripts under `~/.cache`, procedure in AGENTS.md).

**Inherited claims re-verified?** "The server needs `--analytics-opt-out`" from the first session was wrong and is gone. "Profiles survive a restart" holds for a graceful stop with or without the write-ahead log (probe: 334 names after restart); the log's value for crashes is inferred from its purpose, not tested by a crash.

## f) Next

First hour: 1, 2.

| # | Task                                                                                                                                                                                                       | Where                                                                                            | Why                                   |
| - | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------ | ------------------------------------- |
| 1 | Deploy when the box is calm (the watcher is armed), then `bash ~/.cache/perf-eval/probe/verify.sh`: units, hot-tier mount, three endpoints, a non-empty profile, the collector file, §28 in the deploy log | existing queue row "Deploy the Parca continuous-profiling stack, then prove profiles from bytes" | the deliverable                       |
| 2 | Flip the three "deploy pending" statements (FEATURES row, CHANGELOG entry, runbook lines named in b2) and tick the queue row and its library row                                                           | docs                                                                                             | docs must not claim more than is live |
| 3 | Read the store gauges after a week, then decide a block budget rule                                                                                                                                        | existing `[watch]` row in `docs/todo/monitoring.md`                                              | no retention in Parca 0.29            |
| 4 | Owner decisions: crush upstream filing; the fleet Go/Rust backlog and its first services                                                                                                                   | two existing `[decision]` rows                                                                   | cross-repo blast radius               |

Deliberately not harvested into the queue: items 3 and 4 are already rows; the `nix-import-lint` red and the `extra1-copy` IO storm belong to the sessions that own them (a row from here would be re-derived work for them).

## g) Questions

1. **The deploy goes out as soon as the box has an hour without a guard trip. It ships HEAD, so it also carries whatever other sessions have in tree by then. Say so if you want this wave to go alone.**
2. **The agent costs about a fifth of a core for sampling alone, and the first census writes about 3.7 GB to the Samsung over roughly 20 minutes. Acceptable, or should the agent run on a schedule (work hours) instead of always?**
3. **Previous question 3 stands: which Go or Rust service should be the first real optimization, now that the profiler can name its hot frames?**

## Evidence

- Proven revs: `68c5df2a3` (toplevel eval rc=0), `e23055d11` (last leg, 12 checks)
- Logs: `~/.cache/perf-eval/{eval.out,eval.err,neg-parca.log,neg-parca-control.log,phase3.out,phase3.err,check-names.json,registry-matrix.md}`, `~/.cache/perf-eval/probe/{run2.log,run3.log,phase1.log,phase3.log,deploy-armed.log}`, `~/.cache/perf-eval/deploy.log`
- Research note: `docs/research/2026-12-09_ebpf-continuous-profiling-parca-trial.md` §7
- Runbook: `docs/services/parca.md`
