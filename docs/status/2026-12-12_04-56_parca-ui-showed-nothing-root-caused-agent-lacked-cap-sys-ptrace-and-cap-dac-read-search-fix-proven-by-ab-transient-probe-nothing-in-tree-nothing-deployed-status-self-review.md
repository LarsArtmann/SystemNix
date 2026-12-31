# 2026-12-12 04:56 — Parca showed nothing: the agent could not open other users' mapped executables (two capabilities missing from its sandbox), root cause proven, fix proven by an A/B transient-unit probe, NOTHING changed in tree, NOTHING deployed — status and self-review

Session window: 2026-12-11 18:44 → 2026-12-12 04:56 CET (about 10 h 12 min wall clock, with a pause between the UI capture at about 19:40 and the census at about 00:45 while the second instruction was pending).
Host: evo-x2, kernel 7.3.6, parca 0.29.1, parca-agent 0.49.1 (both units running since 2026-12-11 08:14).
Tree: HEAD `f3da9a8df` at report time (shared tree, moving). **No tracked file was changed by this session before this report.**

Owner request 1 (2026-12-11, about 18:40): "parca.home.lan basically shows nothing. Do we have permissions or scoping issues? FIX IT."
Owner request 2 (about 00:40): read, understand, research, reflect; break it down; execute and verify one step at a time; repeat until done.
Owner request 3 (04:56): stop and write this report, then wait.

**Answer to the question asked: yes, permissions.** The eBPF sampler runs and every health check is green, but `parca-agent` cannot open `/proc/<pid>/map_files/<range>` of any process it does not own, because its `CapabilityBoundingSet` lacks **`CAP_SYS_PTRACE`** and **`CAP_DAC_READ_SEARCH`**. Without that open it never learns which executable a user-space address belongs to, so for every non-root process the user half of every stack is lost and no frame gets a function name. The flamegraph therefore shows kernel symbols under a wall of `0x0` and `0x49ea72`-style placeholders. In the production profile of 2026-12-11 17:42–17:57Z: **0 of 2,468 CPU-seconds carry a named user-space function.** With the two capabilities added, a transient probe agent delivered crush stacks that are 100 % named (`charm.land/bubbletea/v2.(*Program).render`, `github.com/charmbracelet/crush/internal/ui/model.(*UI).View`).

---

## Scope

**Verified in this session, by command or artifact (scratch under `~/.cache/parca-fix/`, not in the repo):**

- Live units: `pgrep -af parca | scripts/redact-argv.sh` (server pid 2188007, agent pid 2188010, full argv), `/proc/<agent>/status` (`CapEff: 00000000c401204000`, `NoNewPrivs: 1`, `Seccomp: 2`), `systemctl cat parca-agent.service` (no `SystemCallFilter`, no `ProtectProc`), `systemctl show parca-agent -p …` (24 sandbox properties), `/proc/<agent>/mountinfo` and `ls /proc/<agent>/root/proc` (all 2330 PIDs visible to the agent).
- Server API on loopback: `/healthz`, `/api/profiles/types` (names `parca_agent`), `/api/profiles/labels/comm/values`, `/api/profiles/query` (HTTP 200, 0.54 s, 257 KB of base64 pprof for a 15-minute merge), `/metrics` (4 `parca_*` families).
- Agent API on loopback: `/metrics` (67 KB, read at 00:5x; the counters quoted below are from that file, `~/.cache/parca-fix/agent-metrics.txt`).
- Journals: `journalctl -u parca-agent` and `-u parca` since 2026-12-11 08:00, classified by message class with a Python one-off (219 agent lines, 70 server lines).
- Caddy access log for the two visits, read with sudo: `/var/log/caddy/access-parca.home.lan.log` (request path, status, duration, size, client).
- The UI as a browser renders it: headless Helium 158 on a throwaway `--user-data-dir` (`~/.cache/parca-fix/profile*`), twice with `--screenshot` and twice driven over `--remote-debugging-pipe` by `~/.cache/parca-fix/cdp.py` (DOM text, flamegraph container HTML, console messages, network log). Screenshots `shot-default.png`, `shot-cdp.png`, `shot-cdp2.png`; outputs `cdp.out`, `cdp2.out`.
- Production profile, frame by frame: `go tool pprof -raw` parsed by `~/.cache/parca-fix/pprofcat.py` (mapping-aware: kernel mapping vs. user mapping, named vs. unnamed).
- Capability matrix: 5 files × 13 capability sets in `sudo systemd-run` transient units (`probe.py`, `probe2.py`, `probe3.py`) plus one bisection over all 41 capabilities (`capbisect.py`). Each cell is a real `head`/`stat`/`ls` in a unit whose `/proc/self/status` I printed for three of the sets.
- Source read: profiler fork `parca-dev/opentelemetry-ebpf-profiler` at `6f4be42a31d1` (the commit parca-agent 0.49.1 pins): `process/process.go` (`IterateMappings`, `getMappingFile`), `processmanager/processinfo.go` (the `os.IsPermission` branch), `remotememory/remotememory_linux.go` (`ProcessVMReadv`). Kernel `fs/proc/base.c`, `kernel/ptrace.c`, `kernel/fork.c` from the `torvalds/linux` default branch.
- A/B with the real binaries: three runs of `~/.cache/parca-fix/probe-ab.sh` (logs `ab-control.log`, `ab-fixed.log`, `ab-fixedup.log`), each a second parca-agent under the deployed unit's own property list against a scratch Parca server on `127.0.0.1:18115`.

**NOT verified here:**

- Nothing was evaluated, linted, negative-tested or deployed: no `nix eval`, no `nix flake check`, no `scripts/negative-test-lints.sh`, no deploy attempt. The tree is unchanged; production is still in the broken state.
- The fix is proven for **one process** (crush, Go): the upload-enabled run answered only the `comm="crush"` query. Its whole-host and per-process queries came back empty (curl produced no body inside its 60 s limit while the scratch server was busy), so the whole-host named-function ratio in the healthy state is unmeasured.
- Native symbolization (C, C++, Rust) after the fix is not shown in this session. The 2026-12-09 research note says llama-server and monitor365 were symbolized in the trial; I did not re-verify it. A survey of the 206 executables running at 04:1x found 111 with a symbol table and no DWARF, 60 Go binaries with a symbol table and no DWARF, 32 with no symbols at all, and 3 with DWARF.
- Whether profile blocks are ever written: `parca_state_bytes{kind="blocks"}` has read 0 for the whole life of the store while the write-ahead log is at 190 MB, and the server logged "no valid snapshots found" at start. Not investigated.
- The agent error of 00:41:46 (`WriteArrow` … `stream terminated by RST_STREAM with error code: INTERNAL_ERROR`): not investigated; whether samples were lost is unknown.
- Why `/proc/<pid>/maps` is readable with `CAP_SYS_ADMIN` alone (observed in the matrix, not explained by the `torvalds/linux` source I read, which asks for `CAP_SYS_PTRACE`). The kernel source read is the default branch, not the running 7.3.6 tree; the matrix is live measurement and is what the finding rests on.
- Whether a newer parca-agent (v0.52.1 of 2026-12-09) supports Go 1.27 in its Go label loader: three API lookups failed on path or hash and I stopped.
- Which system generation deployed Parca, and how it got past the deploy gates on 2026-12-11 morning: not looked up.
- `MemAvailable` fell from 28.7 GB (18:57) to 15.0 GB (05:01) during the session; I did not investigate what grew. My own scratch on the `/run` tmpfs was up to 3.6 GB between 03:33 and 05:01 and is deleted.
- The owner's browser was not driven: the UI evidence comes from headless Helium on this host, which is the same browser and policies but not the owner's window.

---

## 1. What was wrong, in order of evidence

### 1.1 The UI (what the owner saw)

- Headless load of `https://parca.home.lan/` with a fresh profile: a "What's new in Parca 0.29.1" dialog covers the page and the flamegraph area behind it is blank (`shot-default.png`). On the second visit the dialog is gone and the flamegraph is an **SVG** whose first level under `root` is a frame labelled `0x0`, 1493 of 1632 px wide (91.5 %), followed by frames labelled `0x49ea72`, `0x4a05c0`, `0x49e9e9`, `0xaeb4`, `0x464878` and so on (`cdp2.out`). The footer reads "Showing 4,363,315,710,934 values." The metrics graph above it draws lines. Console: `Trimmed 11,631,578,738 (0.267%) too small values.` and two `<svg> attribute width: A negative value is not valid` errors.
- Caddy's access log for the owner's two visits (2026-12-11 16:06:05–16:06:10 and 18:34:41–18:36:38, client 192.168.1.22, LAN bypass): every API call is HTTP 200 with a body (`Query` 194,508 and 149,876 bytes, `QueryRange` about 1.1 MB). The server delivers data; the browser renders it; what it renders has no names.
- A false lead I followed first: the CDP dump reported `canvases: []` and I took the blank area for a rendering failure. Parca 0.29 draws the flamegraph as SVG, not canvas. Reading the container's HTML settled it.

### 1.2 The data (what the store holds)

Production merge over 2026-12-11T17:42Z–17:57Z, all processes, 2,468 CPU-seconds in 15,489 samples (`pprofcat.py`):

| Measure                                          | Value                                       |
| ------------------------------------------------ | ------------------------------------------- |
| Samples carrying any user-space frame            | 477 s (19.3 %)                              |
| Samples carrying a **named** user-space function | **0 s (0.0 %)**                             |
| Flat time, kernel symbols                        | 22,988.6 s                                  |
| Flat time, user mapping without a function name  | 3,777.5 s, of which `parca-agent` 3,579.7 s |
| Flat time, mapping `UNKNOWN`                     | 18.9 s                                      |

The only user-space code in the profile at all is the agent's own, unnamed. Every other process appears as kernel frames ending at `entry_SYSCALL_64_after_hwframe`: the part of the stack above the syscall entry is missing.

### 1.3 The agent (why the data looks like that)

Counters at about 16.5 hours of uptime (`agent-metrics.txt`; the profiler's metrics carry no `parca_` prefix):

| Counter                                       | Value          | Meaning                                              |
| --------------------------------------------- | -------------- | ---------------------------------------------------- |
| `agent_num_proc_attempts`                     | 12,112,068     | /proc synchronisation attempts                       |
| `agent_num_generic_pid`                       | 3,950,739      | samples for PIDs with no mapping information         |
| `agent_num_exe_id_loaded_to_ebpf`             | **89**         | executables the eBPF program can attribute frames to |
| `agent_hashmap_pid_page_to_mapping_info_size` | 1,186          | mapping pages known to eBPF                          |
| `bpf_native_attempts`                         | 3,697,282      | native unwind attempts                               |
| `bpf_native_frames`                           | 3,291,947      | frames produced                                      |
| `bpf_native_errors_wrong_text_section`        | **16,485,689** | frame PC not in a known executable mapping           |
| `bpf_errors_empty_stack`                      | 13,906,587     |                                                      |
| `bpf_num_unknown_pc`                          | 9,209,507      |                                                      |
| `agent_time_total_proc_parse`                 | 12,786 s       | 21 % of a core spent re-reading /proc                |
| `process_cpu_seconds_total`                   | 9,981 s        | 17 % of a core in total                              |

Journal since start: **128** "Attempting to upload" lines (the 2026-12-09 trial uploaded 947 build IDs in 180 seconds), 32 warnings of which 23 are `open original file: open /proc/<pid>/map_files/<range>: permission denied` and 7 are `no such process`. The 128 binaries are those of root-owned processes only (systemctl, loginctl, bootctl, pgrep, ping, rsync, python3.14, the nix daemon and its libraries, the agent itself). Not one binary of a process owned by `lars` was ever uploaded.

Store: `parca_debuginfo_build_ids 121`, `parca_state_bytes{kind="debuginfo"}` 81 MB (trial: 1,477 build IDs, 3.7 GB), `{kind="wal"}` 190 MB, `{kind="blocks"}` 0.

Monitoring at the same time: Gatus "Parca", "Parca Profile API" and "Parca Agent" green, `parca_profile_fresh{window="10m"} 1`.

### 1.4 Root cause

parca-agent opens a process's mapped executable through `/proc/<pid>/map_files/<start>-<end>` (`process/process.go`, `getMappingFile`). On this kernel that path has three gates, and the unit passes one of them:

| Gate                                                                      | Needs                                       | Deployed set has it |
| ------------------------------------------------------------------------- | ------------------------------------------- | ------------------- |
| Search the `map_files` directory (mode `0500`, owned by the target's uid) | `CAP_DAC_READ_SEARCH` or `CAP_DAC_OVERRIDE` | no                  |
| `mm_access()` on a process of another user                                | `CAP_SYS_PTRACE`                            | no                  |
| Follow the magic link (`checkpoint_restore_ns_capable`)                   | `CAP_SYS_ADMIN` or `CAP_CHECKPOINT_RESTORE` | yes                 |

Measured (`probe3.py`, target: crush, pid 25646, uid 1000):

| Capability set                                                  | `/proc/pid/maps` | open `map_files/<range>` | `/proc/pid/root/.../exe` | `/proc/pid/auxv`  |
| --------------------------------------------------------------- | ---------------- | ------------------------ | ------------------------ | ----------------- |
| deployed (`SYS_ADMIN BPF PERFMON SYS_RESOURCE IPC_LOCK SYSLOG`) | OK               | Permission denied        | Permission denied        | Permission denied |
| deployed + `CAP_SYS_PTRACE`                                     | OK               | Permission denied        | OK                       | Permission denied |
| deployed + `CAP_DAC_READ_SEARCH`                                | OK               | Permission denied        | Permission denied        | OK                |
| deployed + **both**                                             | OK               | **OK**                   | OK                       | OK                |

Cross-checks from the same matrix: `SYS_PTRACE + DAC_OVERRIDE` reaches the third gate and fails with "Operation not permitted"; `SYS_ADMIN + DAC_OVERRIDE` fails with "Permission denied"; a bisection over all 41 capabilities found no single capability that suffices ("neither half works"). The error is silent in the agent: `processinfo.go` ignores a permission error from the mappings read ("Exiting here keeps the PID in the eBPF maps so we avoid a notification flood"), and the upload path logs a warning only for the few processes whose mapping list it did read.

The journal's `permission denied` lines pointed at this class; I first concluded from them that `CAP_SYS_PTRACE` alone was missing. Two probes refuted that before anything was written.

### 1.5 Proof that the fix works (A/B with the real binaries)

Each run: a second parca-agent for 170–200 s under the deployed unit's own property list, against a scratch server as user `lars` on `127.0.0.1:18115`, state on `/run` (tmpfs), stopped and collected afterwards.

| Counter after the run                         | control (deployed set) | fixed (+ `CAP_SYS_PTRACE` + `CAP_DAC_READ_SEARCH`) |
| --------------------------------------------- | ---------------------- | -------------------------------------------------- |
| `agent_num_exe_id_loaded_to_ebpf`             | 19                     | 1,034                                              |
| `agent_hashmap_pid_page_to_mapping_info_size` | 485                    | 32,058                                             |
| `agent_stack_delta_extraction_success`        | 19                     | 1,034                                              |
| `agent_num_generic_pid`                       | 7,715                  | 1,430                                              |
| `agent_num_proc_attempts`                     | 48,020                 | 5,683                                              |
| `bpf_native_frames`                           | 10,143                 | 262,132                                            |
| `bpf_native_errors_wrong_text_section`        | 46,340                 | 653                                                |
| `bpf_errors_empty_stack`                      | 38,051                 | 330                                                |
| `bpf_num_unknown_pc`                          | 40,562                 | 29                                                 |
| `process_cpu_seconds_total`                   | 23.51                  | 15.34                                              |

Profiles read back from the scratch store:

| Run     | Uploads | crush: CPU-seconds / samples | samples with any user frame | samples with a named user function     |
| ------- | ------- | ---------------------------- | --------------------------- | -------------------------------------- |
| control | off     | 37 / 275                     | 0 %                         | 0 %                                    |
| fixed   | off     | 668 / 6,951                  | 100 %                       | 0 % (all frames "mapping only: crush") |
| fixed   | on      | 1,718 / 13,753               | 100 %                       | **100 %**                              |

Named frames in the last run: `runtime.goexit` 1651 s flat, `charm.land/bubbletea/v2.(*Program).eventLoop`, `(*Program).Run`, `(*Program).render`, `github.com/charmbracelet/crush/internal/ui/model.(*UI).View`, `(*UI).Draw`, `charm.land/fang/v2.Execute`. Uploads: 1,275 attempted in 200 s, 5 failed, all five `no such process`, none `permission denied`. The scratch store held 67 MB of state and 719 MB of extracted debuginfo cache when measured.

So two things are needed and both were missing in production: the mapping resolution (capabilities) and the debuginfo upload (which needs the same open). With uploads off, user stacks are complete but unnamed.

---

## 2. a) FULLY DONE

Nothing in the repository. This session changed no tracked file before this report. What is complete is the diagnosis, and it is reproducible from the scratch files named in the scope:

1. **Root cause identified and measured** (section 1.4): three kernel gates, two capabilities missing. Evidence: the matrix and the bisection (`probe3.py`, `capbisect.py`, outputs in this report).
2. **Fix validated against the real binaries** (section 1.5): `probe-ab.sh` runs `control`, `fixed`, `fixedup`; logs `ab-*.log`.
3. **The blind spot named**: all three Gatus checks, the freshness gauge and the 2026-12-09/10 probes pass in a state where the product has no usable output.
4. **Scratch cleaned**: probe units stopped (`systemctl list-units 'parca-probe2-*'` empty), `/run/parca-probe-fix` deleted (it had grown to 3.6 GB on tmpfs), no headless Helium left (`pgrep -af 'parca-fix/profile'` empty). The production units were not touched.

## 3. b) PARTIALLY DONE

| Item                     | What works now                                                                                                                              | What remains                                                                                                              | Blocker                      | Effort |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------- | ---------------------------- | ------ |
| The fix itself           | Proven in a transient probe                                                                                                                 | Add `CAP_SYS_PTRACE CAP_DAC_READ_SEARCH` to `CapabilityBoundingSet` in `modules/nixos/services/parca.nix:398` (two words) | none, stopped on owner order | S      |
| Guard against recurrence | The broken-state signature is known (`wrong_text_section` / `native_attempts` = 4.5 broken, 0.0025 fixed; `exe_id_loaded` 89 against 1,034) | Eval assertion, negative legs, textfile metrics, SigNoz rule                                                              | none                         | M      |
| Verification method      | `pprofcat.py` reads a merged pprof and names the unsymbolized share                                                                         | Move the check into post-deploy §28 and the collector                                                                     | none                         | M      |
| Documentation            | This report                                                                                                                                 | Runbook, AGENTS.md, TODO rows, research-note annotation                                                                   | none                         | S      |

## 4. c) NOT STARTED

- Module change, assertion and negative legs (group `parca` in `scripts/negative-test-lints.sh` has six legs today; none covers capabilities beyond `CAP_SYSLOG` + `CAP_BPF`).
- Evals (`nix eval .#nixosConfigurations.evo-x2…toplevel.drvPath`, `nix flake check --no-build`), `nix fmt` on the touched files.
- Deploy and the post-deploy proof from production bytes (API profile with named functions for lars-owned processes, UI screenshot, agent counters, journal, post-deploy §28).
- Harvest of this report's follow-ups into `TODO_LIST.md` and `docs/todo/monitoring.md` (see section 6).
- Runbook `docs/services/parca.md`: it says "Its sandbox differs from `harden {}` in exactly four places" and lists the capability set as sufficient; both statements are wrong for non-root processes.
- `AGENTS.md` lesson.

## 5. d) TOTALLY FUCKED UP

1. **Parca has been blind in production since it was deployed** (2026-12-11 08:14). Severity: the feature the owner asked for delivers nothing; no data loss, no other service affected. Root cause: section 1.4. Mitigation: none live; the fix is two words.
2. **The acceptance proof of the 2026-12-09/10 wave never looked at a frame.** The probes counted `comm` label values ("320 comm names in 45 s", `run3.sh`), which come from the kernel side of the sampler and are complete even when no mapping can be resolved. The symbolized profiles in the research note (§4) were taken with an agent started outside systemd, with the full root capability set. The capability list entered the module in the unit-shape phase and was never re-checked against symbolization. Severity: this is the second time in this repo in a week that a gate passed on a proxy (the mic-monitor lesson of 2026-11-27 is the same shape).
3. **All existing signals are green in the broken state.** Three Gatus checks, `parca_profile_fresh{window="10m"} 1`, system-health, post-deploy §28. Severity: the next regression of this class is invisible again.
4. **The open TODO row is wrong.** `TODO_LIST.md:352` and `docs/todo/monitoring.md:480` say the stack is "NOT deployed". It has been running for 20 hours. Its second half ("then prove profiles from bytes") was never done.
5. **Profile blocks are never written.** 0 bytes of blocks against a 190 MB write-ahead log after 16.5 hours, and "no valid snapshots found" at start. The runbook expects a block about every 64 MB of log. If the log only grows, the hot-tier subvolume fills and a crash loses more than the log claims. Unknown cause; not investigated.
6. **The broken agent is the host's largest user-space CPU consumer.** 3,580 flat frame-seconds of 2,468 CPU-seconds sampled in the window, about 17 % of a core over its life, most of it re-reading `/proc` for "generic" PIDs that can never be resolved (`agent_max_proc_parse_us` 530 s for one parse). The fix removes the loop (15.34 s against 23.51 s of CPU in the two 170 s runs) but the census that follows it costs more for about 20 minutes.
7. **A stream error at 00:41:46**: `WriteArrow` ended with `RST_STREAM … INTERNAL_ERROR` after 68 s. Amount of lost samples unknown.
8. **The UI makes third-party requests on load**: `api.iconify.design` (icon sets) and `api.github.com` (the changelog) appeared in the headless run's network log. An operator browser on a blocked or offline network gets no icons, and every page load tells two third parties the page was opened.
9. **The box was in an IO storm for the whole session** (io PSI `some` avg10 87–97 % from 18:57 to 04:1x, load average 24–96). Any deploy of the fix will be refused until it calms, and the first-start census adds IO at the worst time.
10. **Log flood waiting behind the fix**: with the capabilities in place the agent logged 2,324 `Failed to load executable info for PID … deferred FileID` lines in 200 s for one process (pipewire), and one `unsupported Go version go1.27.4 (need >= 1.13 and <= 1.26)` per Go binary discovered (45 in that run). The second is bounded (one per new binary); the first is not.

## 6. e) WHAT WE SHOULD IMPROVE

**Process**

1. **Prove a data product from its output, never from its plumbing.** For Parca the output is a frame with a function name. Every future check for a pipeline that transforms data should state the one sentence it guarantees ("a profile of process X names at least one function of X") and test that sentence. Rule to add to AGENTS.md next to "prove a capture from bytes".
2. **A capability claim needs a live matrix.** Reading a journal error named the right class and the wrong capability twice. A ten-line transient-unit probe answers in one second per cell. Any unit that runs as root with a reduced bounding set and touches `/proc` of other users should get the matrix at module-review time, and the result should be an assertion.
3. **Start with the component's own counters.** `curl :8116/metrics` showed `exe_id_loaded 89` and `generic_pid 3.9M` within one command. I reached it after about six hours of UI and bundle work. Order for next time: component metrics, then journal census, then API bytes, then UI.
4. **Scratch that can reach gigabytes does not belong on tmpfs.** I put the scratch store on `/run` because the units carry `PrivateTmp=yes`, and only measured it at cleanup (3.6 GB of RAM on a box whose `MemAvailable` was falling).
5. **Write the finding down the moment it is proven.** The root cause was proven at about 02:00 and nothing in the repo says so until this report.
6. **Session start discipline**: `scripts/session-start-probe.sh` was not run. I did the pre-read that mattered (`rg -il parca docs/status/ docs/todo/` found the parca rows and the wave report).

**Design**

7. **`harden {}` has no notion of "root unit that must inspect other users' processes".** The set `CAP_SYS_PTRACE CAP_DAC_READ_SEARCH` is what a profiler, a system monitor or a debugger service needs on this kernel; today every such unit has to rediscover it (monitor365 had its own `ProtectProc` fight). A documented helper or a comment block in `lib/systemd.nix` would make it a decision instead of an incident.
8. **Liveness and product checks should be named apart in the registry.** "Parca Profile API" passing while the product is dead should say so in its name or its alert text; the runbook already knows this for the agent-dead case.
9. **`parca_profile_fresh` is described as "parca-agent is delivering" and measures only that label values exist.** Rename or add a second gauge with a stricter meaning.
10. **The research note should carry the condition of its measurements.** §4 of the 2026-12-09 note does not say the agent ran outside any sandbox; the module's capability list was derived from the same session's unit probes, which never symbolized anything.

**Tooling worth keeping**

11. `cdp.py` (headless Helium over `--remote-debugging-pipe`, stdlib only) is the cheapest way to see a UI as the owner sees it: dialog text, DOM, console, network, full-page screenshot. It generalises the sanctioned "headless Helium on a throwaway profile" pattern in AGENTS.md.
12. `capbisect.py`/`probe.py` generalise to "which capabilities does this binary need": give it a command and it prints the minimal set.
13. `pprofcat.py` turns a merged pprof into the one number that matters (named user-space share).

## 7. f) Things to get done next (33, ranked by impact)

Impact: Critical / High / Medium / Low. Effort: S (< 30 min) / M (30 min–2 h) / L (> 2 h).

| #  | Task                                                                                                                                                                                                                                                    | Impact   | Effort | Category      |
| -- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------ | ------------- |
| 1  | Add `CAP_SYS_PTRACE CAP_DAC_READ_SEARCH` to the agent's `CapabilityBoundingSet` in `modules/nixos/services/parca.nix`                                                                                                                                   | Critical | S      | Bug           |
| 2  | Eval assertion in `parca.nix`: the bounding set contains `CAP_SYS_PTRACE`, `CAP_DAC_READ_SEARCH` and one of `CAP_SYS_ADMIN`/`CAP_CHECKPOINT_RESTORE`; message names the three gates                                                                     | Critical | S      | Quality       |
| 3  | Negative legs (group `parca`): drop `CAP_SYS_PTRACE` fires; drop `CAP_DAC_READ_SEARCH` fires; comment-only control green                                                                                                                                | Critical | S      | Quality       |
| 4  | Deploy when quiescent (`scripts/deploy-when-quiescent.sh --fire`), then prove from production bytes: merged pprof for crush and two other lars-owned processes with named functions, UI screenshot with names, agent counters, journal, post-deploy §28 | Critical | M      | Bug           |
| 5  | Frame-level check in `scripts/post-deploy-check.sh` §28: one merged profile of a lars-owned process must carry at least one named user-space function                                                                                                   | Critical | M      | Quality       |
| 6  | Textfile collector (`scripts/parca-metrics.sh`): read the agent's `/metrics` and export `parca_agent_unwind_error_ratio` (`bpf_native_errors_wrong_text_section / bpf_native_attempts`) and `parca_agent_executables_loaded`                            | High     | M      | Feature       |
| 7  | SigNoz rule "Parca Agent Cannot Resolve Mappings": ratio above 0.5 for 20 min after a 15-minute warm-up, and on an absent series                                                                                                                        | High     | S      | Feature       |
| 8  | End-to-end gauge `parca_profile_named_user_ratio{window="10m"}` from the store's JSON flamegraph report (`meta.function` null against named, kernel mapping excluded) and a rule for a value below 0.5                                                  | High     | M      | Feature       |
| 9  | Fix the stale row in both surfaces (`TODO_LIST.md:352`, `docs/todo/monitoring.md:480`): the stack is deployed; the scope is the capability fix and the proof from bytes                                                                                 | High     | S      | Documentation |
| 10 | Runbook `docs/services/parca.md`: replace "exactly four places" with the real list, add the three-gate matrix, the new metrics and rules, the census memory note, the log classes                                                                       | High     | S      | Documentation |
| 11 | Add the "deferred FileID" line to `LogFilterPatterns` after reading one full line (my output truncated it); keep it out only if it stays bounded once the census is done                                                                                | High     | S      | Bug           |
| 12 | AGENTS.md: "liveness is not the product" sibling of the mic-monitor bullet, with the Parca numbers                                                                                                                                                      | High     | S      | Documentation |
| 13 | Watch the first census after the deploy: agent cgroup memory (the probe peaked at its 2G limit with temp files on tmpfs), duration, IO; then decide `MemoryMax` and whether `--debuginfo-temp-dir` should leave tmpfs                                   | High     | M      | Bug           |
| 14 | Re-verify native symbolization from bytes for symtab-only binaries (llama-server, monitor365, node) after the deploy                                                                                                                                    | High     | S      | Quality       |
| 15 | Investigate why no profile block has been written: WAL 190 MB, blocks 0, "no valid snapshots found"                                                                                                                                                     | High     | M      | Bug           |
| 16 | Annotate the 2026-12-09 research note §4 (inline, non-destructive): its profiles came from an agent outside systemd with full root capabilities                                                                                                         | High     | S      | Documentation |
| 17 | Correct or narrow `parca_profile_fresh`: it reads 1 while the product is blind                                                                                                                                                                          | Medium   | S      | Quality       |
| 18 | Investigate the `WriteArrow` `RST_STREAM INTERNAL_ERROR` of 00:41:46 and whether samples were lost                                                                                                                                                      | Medium   | S      | Bug           |
| 19 | Decide on the UI's third-party calls (owner question 3) and either serve the icon sets locally or restrict `connect-src` in the vHost                                                                                                                   | Medium   | S      | Feature       |
| 20 | Add the capability-matrix harness to `scripts/` (the `probe.py`/`capbisect.py` pair) with a selftest                                                                                                                                                    | Medium   | M      | Tooling       |
| 21 | Document the "root unit that inspects other users' processes" capability pair in `lib/systemd.nix`                                                                                                                                                      | Medium   | S      | Documentation |
| 22 | Port `cdp.py` into `scripts/` as a UI verification helper (DOM text, console, screenshot on a throwaway profile)                                                                                                                                        | Medium   | M      | Tooling       |
| 23 | Re-measure the agent's own CPU share after the fix (18.6 % of sampled time while broken)                                                                                                                                                                | Medium   | S      | Quality       |
| 24 | Look up which generation deployed Parca on 2026-12-11 and correct the wave report's "deploy refused" state                                                                                                                                              | Medium   | S      | Documentation |
| 25 | Find out whether parca-agent v0.52.1 or newer supports Go 1.27 in the Go label loader (this host builds with go1.27.4; the agent logs "unsupported Go version" once per binary; frames are still named by the server)                                   | Medium   | M      | Research      |
| 26 | Runbook trap: Go 1.27 binaries get no agent-side Go labels on 0.49.1; names come from the uploaded file                                                                                                                                                 | Medium   | S      | Documentation |
| 27 | Gatus "Parca Profile API": keep as liveness, say so in the alert text                                                                                                                                                                                   | Medium   | S      | Quality       |
| 28 | Delete `/run/parca-probe` (904 KB, residue of the 2026-12-09 probes, tmpfs)                                                                                                                                                                             | Low      | S      | Cleanup       |
| 29 | Check the negative SVG width error in the metrics graph (`-31px`) on first paint                                                                                                                                                                        | Low      | S      | Bug           |
| 30 | Check the HTTP/2 421 on the first request to `/` in Caddy's log (connection coalescing retry, harmless if it stays one retry)                                                                                                                           | Low      | S      | Bug           |
| 31 | Investigate the `MemAvailable` fall from 28.7 GB to 15.0 GB during the session                                                                                                                                                                          | Low      | S      | Bug           |
| 32 | Record the scratch harness inventory (`~/.cache/parca-fix/`) in the runbook's sources, or delete what is not ported                                                                                                                                     | Low      | S      | Cleanup       |
| 33 | ROADMAP: Parca `scrape_configs` for runtime profiles of the Go services (pprof endpoints), the first item of the 2026-12-09 backlog                                                                                                                     | Low      | L      | Feature       |

Items 1–5 are one change and should land together. Items 6–8 close the blind spot. Everything from 24 down is optional for the fix.

**Harvest.** Not done at authoring time, on purpose: the owner asked for this report and then a stop, and the queue is over its ratchet. The main work already has a row (the stale `[ready]` row named in item 9), so no row is minted for it. Rows to mint at the next harvest, with their library twins in `docs/todo/monitoring.md`: items 6, 7, 8, 15, 18 and 25. The owner questions are open (section 8).

## 8. g) Questions I can not answer myself

1. **Do you accept the two added capabilities?** With `CAP_SYS_PTRACE` and `CAP_DAC_READ_SEARCH` a root agent can read every process's memory and every file on the host. That is what a whole-host profiler is; the alternative I see is an agent that only profiles root's processes, which is what runs now. I recommend adding them and pinning the set with an assertion. Is there a security constraint I do not know about (for example a policy against `CAP_SYS_PTRACE` on this host)?
2. **When should the fix go live?** The deploy will be refused until the IO storm calms, and the agent's first census then reads about a thousand executables and writes gigabytes to the hot tier for about 20 minutes. Deploy at the first quiet window with `deploy-when-quiescent --fire`, or hold it for a maintenance slot?
3. **The UI's third-party calls.** `parca.home.lan` loads icon sets from `api.iconify.design` and the changelog from `api.github.com` on every page load. Should I leave that, serve the icons locally, or block both with a Content-Security-Policy in the vHost (icons and the "What's new" box would then be missing)?

---

## 9. Timeline (CET)

| Time         | Step                                                                                                           |
| ------------ | -------------------------------------------------------------------------------------------------------------- |
| 12-11 18:44  | Processes, listeners, runbook, module read                                                                     |
| 18:48        | API answers; journals; first (wrong) classifier run                                                            |
| 18:57        | REST merge query, 0.54 s                                                                                       |
| 19:05–19:21  | UI bundle fetched; first headless screenshots                                                                  |
| 19:3x        | CDP runs: SVG flamegraph with `0x0` and hex labels                                                             |
| 12-12 ~00:45 | Journal census; agent counters; the 128-upload finding                                                         |
| ~01:00       | Source read: maps permission branch is silent                                                                  |
| ~01:10–02:00 | Capability matrix and bisection; the three gates                                                               |
| 03:33        | control probe                                                                                                  |
| 03:50        | fixed probe                                                                                                    |
| 04:04        | fixedup probe, first attempt died at start (root could not create its cache dir in a `lars`-owned scratch dir) |
| 04:16–04:22  | fixedup probe: crush 100 % named                                                                               |
| 04:52        | default JSON flamegraph report read from production (`function: null`, mapping `UNKNOWN`)                      |
| 05:01        | scratch deleted, probe units gone                                                                              |
| 04:56–05:1x  | this report                                                                                                    |

## 10. Self-review

**What did I forget?**

- To run `scripts/session-start-probe.sh`.
- To write the finding down when it was proven; it lived in this session's context for three hours.
- To measure my own tmpfs footprint while quoting the host's `MemAvailable`.
- That the kernel source was available before the probes: twenty lines of `fs/proc/base.c` name two of the three gates.

**What is stupid that we do anyway?** Acceptance checks that count inputs. `comm` names, HTTP 200, `parca_agent_num_cpu` present: each was a real measurement of something other than the product.

**What could I have done better?** Ordered the investigation from the agent's counters; refused to guess a capability from an error string; tested the classifier and the metric names against a known value before trusting them (the repo's own rule for pipelines).

**What could I still improve?** Everything in sections 6 and 7; the fix itself is small, the guard is what prevents the third occurrence.

**Did I lie?** No claim in this report rests on memory alone. Two statements in earlier session output were wrong and are corrected here: "the flamegraph canvas is not mounted" (it is SVG) and the first classifier's "named symbol 83 %" (it counted kernel symbols as user symbols).

**Ghost systems?** `scripts/parca-metrics.sh` and the three Gatus checks exist and run, and none of them can see the state the owner complained about. `bpf_*` and `agent_*` counters are exported by the agent and read by nothing.

**Scope creep?** The UI path (bundle, screenshots, CDP) took the longest and gave the owner-visible symptom but not the cause. It was worth one screenshot; the second and third runs were for the self-imposed "see it exactly" standard.

**Split brains?** The runbook and the module comments both say the four sandbox differences are sufficient; both are wrong in the same way, and after the fix both need the same edit in two places (runbook section "Units" and `parca.nix` comment above `CapabilityBoundingSet`).

**Tests?** The existing six negative legs protect the flags and three sandbox settings and none protects the capability set against the kernel's actual requirement.

**Re-verification of inherited claims?** The runbook's "Query API" recipe worked as written. Its statement "the agent is the one privileged unit; its sandbox differs in exactly four places, each proven necessary by a transient-unit trial" is true as a list of what was tried and false as a list of what is sufficient.
