# eBPF performance profiling: Parca in tree and not deployed, crush found as the host's top CPU consumer, Go/Rust posture measured — status and self-review

**Scope.** This report covers one session's work (2026-12-09 12:24 to 19:39 CET) on three questions from the owner: eBPF-based performance sampling for the host, what else to improve in our own Go and Rust projects, and what crush's debug mode teaches. Tree pinned at `806e47750` (`git rev-parse --short HEAD` at 19:39).

**Verified this session, by command or artifact:**

- eBPF sampling works on this kernel (7.3.6): `sudo timeout -s INT 60 bpftrace -q -e 'profile:hz:49 { @[comm, pid] = count(); }'` returned 92,544 samples (`~/.cache/perf-eval/live/survey-comm-60s.txt`).
- Parca 0.29.1 and parca-agent 0.49.1 (locked nixpkgs) run on evo-x2: three unsandboxed trials and three sandboxed ones, logs under `~/.cache/perf-eval/parca-trial/`.
- Symbolized profiles were pulled through the REST API and read with `go tool pprof -top` (crush, llama-server, compile, gatus, node_exporter, ai-meter, cvagent, caddy, dnsblockd, monitor365-server).
- Per-process CPU of 87 crush processes over 60 s: two `ps -o times` snapshots (`~/.cache/perf-eval/live/crush-delta.txt`).
- Fleet posture: `~/.cache/perf-eval/inventory/{go,rust}.tsv` (222 Go roots, 14 Rust roots).
- The four new systemd units evaluate on evo-x2: `nix eval .#nixosConfigurations.evo-x2.config.systemd.services --apply …` rc=0 in 22 s (`~/.cache/perf-eval/eval/units.json`).
- parca-agent starts, attaches and delivers under the real unit's sandbox: transient-unit trial 3 (`~/.cache/perf-eval/parca-trial/sandbox-trial3.log`).

**Not verified, and why:**

- **The full eval audit of the Parca wave.** The only toplevel eval (`nix eval --raw .#nixosConfigurations.evo-x2.config.system.build.toplevel.drvPath`) died rc=102 after 147 s with "contents have changed … Make sure files do not change during evaluation" (tree churn from parallel sessions while I kept editing). It failed of churn, so it proves nothing either way.
- **The four negative legs** in `scripts/negative-test-lints.sh` group `parca` were written and never run.
- **Nothing is deployed.** No unit from this session exists on the live system.
- **Steady-state cost of the agent** after the first census (the trials were 3 to 20 minutes on a host with five parallel sessions).
- **Profile-block retention** in Parca: no setting found; absence not proven against upstream docs.
- **The two crush rendering hypotheses** in the research note (terminal area, per-frame stringification).
- **rpi3-dns**: the module is disabled there; the shared DNS list now carries `parca` and I did not check how the Pi answers for it.

## a) Fully done

| Item                                                                                                                                    | Where                                                                        | Evidence                                                       |
| --------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------- | -------------------------------------------------------------- |
| Stack decision with alternatives weighed                                                                                                | `docs/research/2026-12-09_ebpf-continuous-profiling-parca-trial.md` §2       | releases and READMEs read through `gh api`; SigNoz source grep |
| Parca module: server, eBPF agent, metrics collector, debuginfo prune, registry entry, tile, two Gatus checks, catalog entry             | `modules/nixos/services/parca.nix`                                           | unit eval rc=0, `units.json`                                   |
| Ports `parca = 8115`, `parca-agent = 8116`                                                                                              | `lib/ports.nix`                                                              | live-probed free (`ss -ltnH`, 8115 and 8116 had no listener)   |
| DNS name and host enable                                                                                                                | `platforms/common/dns-local.nix`, `platforms/nixos/system/configuration.nix` | parse OK, unit eval                                            |
| Hot-tier state entry (`cow = false`, anti-shadow wiring)                                                                                | `services.hot-db.entries.parca` in `configuration.nix`                       | unit eval                                                      |
| Freshness and storage collector, shellcheck clean                                                                                       | `scripts/parca-metrics.sh`                                                   | `shellcheck` rc=0, `bash -n` OK                                |
| Tile mark                                                                                                                               | `assets/parca-logo.svg`                                                      | fetched from parca `v0.29.1`, fill set to `#FFB97D`            |
| Agent sandbox proven and pinned: `ProtectKernelTunables=false`, `ProtectKernelLogs=false`, `ProtectHome=false`, caps incl. `CAP_SYSLOG` | module + two `config.assertions`                                             | transient-unit trials 1 to 3                                   |
| Runbook                                                                                                                                 | `docs/services/parca.md`                                                     |                                                                |
| Research note with every measured number                                                                                                | `docs/research/2026-12-09_ebpf-continuous-profiling-parca-trial.md`          |                                                                |
| crush debug mode read from source                                                                                                       | research note §5                                                             | clone at `6aa202d6c`, `~/.cache/perf-eval/crush-src`           |
| Fleet posture inventory                                                                                                                 | research note §6                                                             | TSVs above                                                     |
| Trial scratch removed (9.1 GB)                                                                                                          | `~/.cache/perf-eval/parca-trial/data*`, `debuginfo2`                         | `du` reads 42 MB for the whole topic dir                       |
| Leftover Parca state in the repo root removed                                                                                           | `data/metastore`                                                             | trashed and purged, `ls -d data` fails                         |

## b) Partially done

1. **Parca wave: in tree, not deployed, audit unproven.** Units render; the agent runs under the sandbox; the toplevel eval that forces every eval-time audit has not passed once (churn), and the negative legs never ran.
2. **crush finding: measured, not explained.** The profile says the cost is terminal rendering; why an active session needs that many redraws is open, and nothing was tested or filed.
3. **Storage safety.** Debuginfo is pruned at 14 days and growth is metered. Profile blocks have no retention and only a gauge.
4. **Alerting.** Gatus covers the UI and the query API. `parca_profile_fresh` is emitted and has no alert rule: the one gauge that catches "stopped sampling" is not wired to a notification.
5. **Harvest.** One queue row (deploy and verify) and three library-only rows landed with this report; the rest of section f is not in the TODO system.
6. **Documentation set.** Runbook and research note exist. CHANGELOG, FEATURES.md, DOMAIN_LANGUAGE.md, the research index and the generated Service Matrix in `docs/agents/integration-registry.md` do not know the service yet (`checks.registry-matrix-drift` will be red until the matrix is regenerated).

## c) Not started

- Deploy and live verification (the "Verify by hand" block of the runbook).
- Parca `scrape_configs` for Go services that expose pprof.
- Every fleet lever from the inventory: BuildFlow benchmark step, go-appkit pprof default, Rust release-profile defaults, PGO pilot, `GOMEMLIMIT`/`GOGC` sweeps.
- gatus `pat()` audit (80 % of gatus CPU in `path/filepath.Match`).
- On-demand flamegraph app (`nix run .#perf-flame`), off-CPU profiling trial.
- A Pareto plan file under `docs/planning/` (see d4).

## d) Totally fucked up

1. **I wrote Parca state into the repo root and the auto-commit daemon committed it.** Trial scripts launched with `bash ~/.cache/…/run-trial2.sh` from the tool's default working directory (the repo). Parca's default `--storage-path` is `data`, relative, so `data/metastore/*` (badger files, `LOCK`) appeared in the tree at 13:48 and rode daemon commits at 13:49, 19:13 and 19:40. At 19:39 `git status` showed staged deletions for those paths and `/data/` was already in `.gitignore` (line 229, landed in `7e2241a69`): another session or the daemon removed them from HEAD. I trashed the remaining working-tree directory. HEAD no longer carries the files; history does (harmless state files, no secrets). Cause: no `cd` inside the trial script.
2. **The verification run was invalidated by my own editing.** I started the toplevel eval and kept working in the same tree. The repo already documents the fix (prove a toplevel from a detached worktree) and I did not apply it.
3. **About a dozen calls spent finding the query API shape**: grpcurl against gRPC, a REST prefix that is `/api`, a profile type that needs `:delta`, REST fields that are not sample counts. `pkg/server/server.go` (one file) had the route mount; reading it first would have saved all of it.
4. **The Pareto-planning skill was loaded and not followed.** It requires a plan written to `docs/planning/<date>_SUPERB_*.html`; no plan file exists and no `EXECUTING` marker was set. The research note and this report hold the breakdown instead. That is a deviation from the house process, not a decision I made explicitly.
5. **First stack sample overflowed.** `bpftrace` with `ustack(14)` and `kstack(8)` over 92 processes filled the default 4096-key map; 95 % of the kernel stacks were lost and the run was wasted.
6. **Agent resource cost was measured against the wrong PID** in trial 2 (`pgrep | head -1` returned the `sudo` wrapper): the 54 MB and 0 s in `trial2.log` are wrong. Trial 3 read the agent's own `/metrics` and is the number that counts (22 % of a core, 337 MB RSS, during executable discovery).

## e) What we should improve (self-review)

**What did you forget?** To `cd` inside scratch scripts (d1). To freeze a worktree before a toplevel eval (d2). The generated Service Matrix and the other living docs that every new service must touch. An alert rule for the freshness gauge. The research index row. To size the bpftrace map before sampling.

**What is stupid that we do anyway?** A profiling daemon on a box that builds all day re-uploads DWARF for every new test binary; the fix is upstream (agent 0.52 has `--symbolize-go`), and the nixpkgs-locked agent is 0.49.1. Separately: 92 crush sessions were open, 26 of them each redrawing a terminal for a fifth of a core. And `LogFilterPatterns` hides every future error that contains "key too big for map".

**What could you have done better?** Read the route registration before calling an API. Write the trial script with absolute paths. Run the negative legs while writing docs instead of after. Keep one frozen worktree for the whole session's evals.

**What could you still improve?** Everything in b) and c), in the order of section f.

**Did you lie?** No claim below was knowingly false, and three were corrected in session: (1) I first assumed idle crush sessions burn CPU; the 60 s per-process measurement showed idle sessions at 0 (46 of 87 under 1 %), and the research note says so. (2) My first reading of the per-service table showed "no samples" for six services; that was a regex that did not match `ms` units. (3) Trial 2's agent cost figures were wrong (d6) and are not used anywhere.

**Scope creep?** Yes, in research depth: three upstream stacks evaluated, six services profiled, a fleet inventory. None of it was wasted for the question asked, but the deploy did not happen.

**Did we remove something useful?** No. Scratch data only.

**Split brains?** The profile-type string `parca_agent:samples:count:cpu:nanoseconds:delta` is spelled in the module header, the runbook and the research note; the API is the truth and the copies will drift when the agent version changes. The sandbox contract exists once (the module) and is pinned by assertions; my trial copy under `~/.cache` is not in the repo.

**Ghost systems?** One candidate: `parca_profile_fresh` is produced and never alerted on until a SigNoz rule exists. It should stay: it is the one signal the Gatus checks cannot give. Wire it (f3).

**Tests?** Four negative legs exist and are unrun; the collector script has shellcheck and no fixture (an empty-`labelValues` answer and a populated one should be fixture-tested, the way §15's padded selftest was). No VM test: BPF needs the real kernel, so the sandbox trial is the integration test and is not repeatable from `nix flake check`.

**Inherited claims re-verified?** Two: SigNoz has no profiling (grep of the locked source, not the September note) and Parca has no retention setting (config struct and `--help` at the locked tag, not a memory). Both still stand at their sources.

## f) Next

First hour: 1, 2, 3, 4.

| #  | Task                                                                                                                                                     | Where                                          | Why                                       |
| -- | -------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------- | ----------------------------------------- |
| 1  | Prove the wave from a detached worktree: toplevel eval, then `CASES=parca bash scripts/negative-test-lints.sh` (4 legs)                                  | worktree at HEAD                               | nothing is verified until this is green   |
| 2  | Deploy in an owner window (the hot-db bootstrap creates `hot/parca`), then the runbook's "Verify by hand" block and a 10-minute `{comm="crush"}` profile | `nix run .#deploy`                             | the deliverable                           |
| 3  | SigNoz rules: `parca_profile_fresh == 0 for 15m`; `parca_state_bytes` above a budget                                                                     | `modules/nixos/services/_signoz-alerts.nix`    | closes the ghost gauge                    |
| 4  | Regenerate the Service Matrix; CHANGELOG, FEATURES.md, DOMAIN_LANGUAGE.md ("continuous profiling", "Parca"); research index row                          | docs                                           | `registry-matrix-drift` is red until then |
| 5  | Add a Parca leg to `post-deploy-check.sh` (API names `parca_agent`; a fresh profile exists)                                                              | `scripts/post-deploy-check.sh`                 | deploy-time proof                         |
| 6  | gatus: list every `pat()` condition and the body size it runs against; move the large ones to cheaper conditions; confirm with a new profile             | `gatus-config.nix` + modules                   | 80 % of gatus CPU                         |
| 7  | crush: test the two hypotheses in a controlled session (terminal area, `displaywidth.Options.String` per frame)                                          | local                                          | needed before any upstream claim          |
| 8  | crush: file upstream with the profile, per verify-before-filing and github-voice                                                                         | parca is unrelated; target charmbracelet/crush | 4 to 6 cores of the host                  |
| 9  | Local policy: fewer concurrent TUI sessions, unattended jobs as `crush run`                                                                              | habit                                          | same finding, no code                     |
| 10 | Close the leftover monitors (2 btop, nvtop, iotop: about 1.3 cores in the sample) and add a stale-monitor notice                                         | host                                           | free CPU                                  |
| 11 | BuildFlow `go-bench` step with a benchstat gate (owner decision g3)                                                                                      | BuildFlow repo                                 | 97 of 222 repos have no benchmark         |
| 12 | go-appkit preset: pprof on loopback, debug-mode contract (owner decision g3)                                                                             | go-appkit repo                                 | 20 of 222 repos import pprof              |
| 13 | Rust release-profile defaults after monitor365 (owner decision g3)                                                                                       | BuildFlow or template                          | 13 of 14 repos ship the default           |
| 14 | Parca `scrape_configs` for the first services that expose pprof                                                                                          | `parca.nix` option                             | heap, goroutine, block, mutex             |
| 15 | PGO pilot on one hot service: `default.pgo` from a runtime CPU profile, benchstat before and after                                                       | that service                                   | 0 of 222 have one                         |
| 16 | `GOMEMLIMIT` near `MemoryMax` and a `GOGC` sweep on the three hungriest services                                                                         | those modules                                  | 39 of 222 mention either                  |
| 17 | Read `parca_state_bytes` and `parca_debuginfo_build_ids` after 7 days; decide a block budget or a prune path                                             | watch row                                      | no retention in Parca 0.29                |
| 18 | Trial parca-agent 0.52 with `--symbolize-go` and uploads off (nixpkgs bump or override)                                                                  | upstream                                       | would end the debuginfo churn for Go      |
| 19 | Fixture test for `scripts/parca-metrics.sh` (empty and populated `labelValues` answers)                                                                  | tests                                          | the padded-selftest lesson                |
| 20 | On-demand `nix run .#perf-flame -- <unit>` (bpftrace to SVG)                                                                                             | flake app                                      | profiles without the UI                   |
| 21 | Off-CPU trial (`services.parca.agent.offCpuProbability`) for cvagent and ai-meter latency                                                                | option exists                                  | where waiting time goes                   |
| 22 | llama-server: check whether the ROCm event loop can poll instead of spin (`BusyWaitSignal` 45 % of its CPU)                                              | env, upstream                                  | measure first                             |
| 23 | cvagent: the streamed-LLM JSON decode is 27 % flat of its CPU                                                                                            | cvagent repo                                   | project-level fix                         |
| 24 | node_exporter scrape cost (`Gather` sort and consistency check)                                                                                          | collector tuning                               | low priority                              |
| 25 | Build tooling share (about 17 % of busy CPU in the sample): measure cache hit rates of repeated builds and evals across sessions                         | host-level                                     | biggest controllable block after crush    |
| 26 | Write the session lesson into `AGENTS.md`: scratch servers never run from the repo cwd; the daemon commits what they write                               | `AGENTS.md`                                    | d1                                        |
| 27 | dnsblockd pprof: the existing `[decision]` row now has a consumer (Parca scraping)                                                                       | `docs/todo/services.md`                        | pointer only                              |
| 28 | Check how rpi3-dns answers for `parca.home.lan` and whether the catalog shows it as not deployed there                                                   | `dig`, catalog                                 | unverified side effect                    |
| 29 | Make the `LogFilterPatterns` suppression narrower or drop it once the agent is bumped                                                                    | `parca.nix`                                    | it hides same-text errors                 |
| 30 | Replace the copied profile-type string by one definition the runbook and module header both cite                                                         | docs                                           | split brain                               |

Deliberately not harvested into the queue: items 6 to 30. They are proposals from one session and the queue takes three new rows per session at most; item 6 is the first to mint once the deploy row closes.

## g) Questions

1. **When may this wave deploy?** It adds a privileged eBPF unit and a new subvolume on the Samsung (`hot/parca`, created by the hot-db bootstrap at activation). Earlier hot-db waves were owner-directed windows, and the box has 16 failed units and other sessions waiting on a deploy. Deploy it alone as soon as f1 is green, or bundle it with the next window?
2. **crush: upstream or local only?** The profile is evidence of 4 to 6 cores spent on terminal rendering across active sessions. Filing it in your name needs f7 first. Do you want it filed upstream (Charm), or only the local policy (f9)?
3. **Which fleet lever first, and on which service?** BuildFlow benchmark gate (f11), go-appkit pprof default (f12) and Rust release profiles (f13) each change every repo they touch. And for the first real optimization campaign (PGO, `GOGC`, JSON decode), which two or three services matter most to you: the ones in this report, or others?

## Evidence

- Research note: `docs/research/2026-12-09_ebpf-continuous-profiling-parca-trial.md`
- Runbook: `docs/services/parca.md`
- Trials and samples: `~/.cache/perf-eval/` (`parca-trial/*.log`, `live/`, `inventory/`, `eval/units.json`)
- crush source: `~/.cache/perf-eval/crush-src` at `6aa202d6c4019f89b27b8b45b265e65f50da1ac9`
