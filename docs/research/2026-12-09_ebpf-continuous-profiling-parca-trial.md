# eBPF continuous profiling on evo-x2: Parca trials, first profiles, and the Go/Rust performance posture

**Date:** 2026-12-09
**Decision:** **ADOPT** Parca + parca-agent (in tree: `modules/nixos/services/parca.nix`, runbook [../services/parca.md](../services/parca.md)). Parca stays a profile store next to SigNoz, which has no profiling at the locked rev.
**Scope:** evo-x2 only. rpi3-dns gets no sampler (886 MiB RAM, SD-card discipline).

Every number below was measured in this session on the live host or read from the named source. A claim without a command behind it is marked `?`.

## 1. The question

"We need a lot more performance out of our projects. Can we set up eBPF-based performance sampling, what else can we improve in our own Go and Rust projects, and what can we learn from crush's debug mode?"

## 2. Stack choice

| Option                                                 | Verdict            | Why                                                                                                                                                                                                                                                                             |
| ------------------------------------------------------ | ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Parca 0.29.1 + parca-agent 0.49.1** (locked nixpkgs) | **ADOPT**          | Two binaries from the locked nixpkgs, own UI, profiles on local disk, no object store, no Grafana. Agent is whole-host and needs no change to any target. Upstream alive (agent v0.52.0 on 2026-11-23, server v0.30.0 on 2026-11-06: `gh api repos/parca-dev/<repo>/releases`). |
| Grafana Pyroscope 2.x + Alloy                          | Rejected           | Pyroscope 2 writes "directly to object storage" and its UI is Grafana Profiles Drilldown (README): object store + Grafana + Alloy for one host.                                                                                                                                 |
| Coroot / DeepFlow                                      | Not re-opened      | Rejected in [coroot-evaluation.md](coroot-evaluation.md) (4.55/10) and [deepflow-evaluation.md](deepflow-evaluation.md); both need their own ClickHouse.                                                                                                                        |
| SigNoz profiles                                        | Absent             | `rg -il profil` over the locked `signoz-src` (`200b332a`): only SigNoz's own `pkg/pprof` self-profiling, no `profiles` store.                                                                                                                                                   |
| bpftrace one-liners                                    | Kept as complement | Already installed. Answers "who is on CPU" in one command (§4), keeps no history.                                                                                                                                                                                               |

Earlier research already pointed here and nothing executed it: [coroot-evaluation.md](coroot-evaluation.md) §10, "Try Grafana Pyroscope for profiling", option "Parca for eBPF Profiling".

## 3. What the trials measured

Parca server as user `lars` on `127.0.0.1:17907`, parca-agent as root, scratch bucket under `~/.cache` (deleted after each trial: 9.1 GB in total).

| Trial     | Settings                                               | Result                                                                                                                                                                   |
| --------- | ------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| 1, 180 s  | defaults                                               | 947 build IDs uploaded, **2.1 GB** debuginfo. 136 `level=ERROR` lines ("batch update: key too big for map").                                                             |
| 2, 20 min | `--debuginfo-strip --debuginfo-compress`, fresh bucket | **1477 build IDs, 3.7 GB** in the bucket + **2.2 GB** extracted cache (`--debuginfo-cache-dir`). Server wrote 3.89 GB, 25 s CPU, RSS 290–325 MB. **42,350** error lines. |
| 3, 10 min | + `--dwarf-unwinding-disable`, same bucket             | +173 build IDs, +0.88 GB. Agent CPU 13.5 s per 60 s (**22 % of one core**) and RSS **337 MB** while rediscovering executables. **5,098** error lines.                    |

Reading:

- **Symbolization is what costs.** Unmodified binaries are uploaded by default; `--debuginfo-strip --debuginfo-compress` are the right flags, and the server keeps a second, extracted copy. Both live in the state directory, so that directory belongs on the hot tier (`services.hot-db.entries.parca`).
- **The error flood is an upstream defect**, not a local misconfiguration: parca-agent#3290 "Stack delta maps fill up on GPU inference nodes: an ERROR per executable, no metric" (open). The deprecated `--dwarf-unwinding-disable` cuts it 4x and does not remove it. The module drops the known line with `LogFilterPatterns`. Profiles are not affected: Go and Rust unwind through frame pointers (verified by the symbolized profiles in §4).
- **No profile retention exists in Parca 0.29** as far as this session could find: `pkg/config/config.go` at `v0.29.1` has `object_storage` and `scrape_configs` only, and `parca --help` lists no retention flag. Profile blocks were 21 MB after 20 minutes. Growth is measured (`parca_state_bytes{kind="blocks"}`), debuginfo is pruned by age, and the retention question is a `[watch]` row.
- **Query API** (grpc-gateway, mounted under `/api`): `GET /api/profiles/query?mode=MODE_MERGE&merge.query=<type>{labels}&merge.start=<RFC3339>&merge.end=<RFC3339>&reportType=REPORT_TYPE_PPROF`. The profile type must carry the `:delta` suffix, without it the answer is an empty profile with HTTP 200:

  ```bash
  curl -sG http://127.0.0.1:8115/api/profiles/query \
    --data-urlencode 'mode=MODE_MERGE' \
    --data-urlencode 'merge.query=parca_agent:samples:count:cpu:nanoseconds:delta{comm="crush"}' \
    --data-urlencode 'merge.start=2026-12-09T12:00:00Z' --data-urlencode 'merge.end=2026-12-09T13:00:00Z' \
    --data-urlencode 'reportType=REPORT_TYPE_PPROF' | jq -r .pprof | base64 -d > crush.pb.gz
  go tool pprof -top crush.pb.gz
  ```

  The REST response's `total` and `filtered` fields read `0` on a profile that holds thousands of samples; they are not a sample count.

## 4. First profiles (evo-x2, trial 2 + 3 window, about 98 minutes)

Whole-host ranking, `bpftrace -e 'profile:hz:49 { @[comm, pid] = count(); }'` for 60 s: 41,609 on-CPU samples, an average of **14.2 cores busy**. Top: crush 35.4 %, llama-server 14.5 %, compile 12.3 %, btop 2.7 %, ps 2.6 %, golangci-lint 1.9 %, node_exporter 1.6 %, nvtop 1.5 %.

Parca merged profile per process (`comm` is the kernel's 15-character name):

| Process                  | CPU time in window | Where it goes                                                                                                                                                                                      |
| ------------------------ | ------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| crush                    | 4128 s             | Terminal rendering: `lipgloss/v2.Style.Render` 26 % cumulative, `x/ansi.stringWidth` 18 %, `ultraviolet` buffer diffing and hashing, grapheme iteration 13 %, `displaywidth.Options.String` 2.3 %. |
| compile (Go)             | 3203 s             | GC 20 % (`tryDeferToSpanScan`, `scanSpan`, `mallocgc`), SSA rewrites 5 %, regalloc 5 %.                                                                                                            |
| llama-server             | 876 s              | ROCm runtime busy-waiting: `BusyWaitSignal::WaitRelaxed` 25 % + `InterruptSignal::WaitRelaxed` 20 % flat.                                                                                          |
| gatus                    | 203 s              | **80 % in `path/filepath.Match`**: `pat()` conditions evaluated on every response body.                                                                                                            |
| node_exporter            | 273 s              | client_golang `Gather`: `MetricSorter.Less`, `checkMetricConsistency` on every scrape.                                                                                                             |
| ai-meter                 | 62 s               | TLS record reads 12 %, `encoding/json/v2` token and string decoding.                                                                                                                               |
| cvagent                  | 34 s               | JSON string decoding 27 % flat (`ConsumeStringResumable`, `AppendUnquote`): the streamed-LLM parse.                                                                                                |
| caddy                    | 17 s               | TLS handshakes (`bigmod.Exp` 14 % cumulative), compression.                                                                                                                                        |
| dnsblockd                | 13 s               | P-384 signature arithmetic 18 %, GC scan.                                                                                                                                                          |
| monitor365-server (Rust) | 40 s               | `duckdb::TaskSchedulerPool::Wait` 6 %, malloc/free 10 %. Fully symbolized.                                                                                                                         |

**crush is the host's largest CPU consumer.** 92 crush processes were alive; `ps -o times` 60 s apart over 87 of them: 375 CPU-seconds in that minute (**6.25 cores**), and the split matters:

- 46 processes under 1 % of a core: **idle sessions cost nothing** (median 0 CPU-seconds).
- 26 processes at 10 % or more (8 at 25 % or more): **every active session spends a fifth of a core on redrawing the terminal**, with a hundred sessions open at once.

What the profile says about the active-session cost: it is TUI work (style rendering, string width, cell diffing), not agent logic. Hypotheses to test before filing upstream (none is verified): render cost scales with terminal area, so a maximized terminal is several times the price of an 80x24 one; `displaywidth.Options.String()` in the hot path looks like a stringification that does not need to run per frame.

## 5. crush's debug mode: what it is

Read from source at `6aa202d6c4019f89b27b8b45b265e65f50da1ac9` (2026-12-09):

- **One switch, three ways in**: `crush --debug`, `option debug true` in the crushrc, `"options": {"debug": true}` in JSON. First wins per workspace. `debug-lsp` is a second, narrower switch.
- **It is a logging mode only.** `internal/log/log.go` `Setup(logFile, debug, …)`: raises slog to `LevelDebug`, turns on `AddSource`, and trims source paths to the module path so build directories never appear. The file is `.crush/logs/crush.log`, rotated by lumberjack at 10 MB, kept 30 days. A second handler writes text to a terminal and JSON to anything else.
- **A reader ships with it**: `crush logs --tail N --follow`, default 1000 lines "for performance", several log files interleaved by time, and it tells you where the full log is.
- **Wire capture with a timing split** (`internal/log/http.go`): an `http.RoundTripper` wrapper that logs request method, URL and body at debug level and every failure with `duration_ms` at any level; responses are logged with `headers_ms` (time to headers) and `body_ms` (whole stream). The body is recorded as it is read, never drained up front ("on a stream EOF only arrives when the turn ends"), only the last 1 MiB is kept ("the useful part of a stall is the last events before it"), and `authorization`, `api-key`, `token`, `secret` headers are replaced by `[REDACTED]`.
- **Slow phases log their duration**: MCP client initialisation, shutdown, and every server request (`internal/server/logging.go`).
- **Panics write their own file**: `log.RecoverPanic` records value, time and stack into `crush-panic-<name>-<timestamp>.log`.
- **Usage accounting**: `internal/usage` reads the provider's quota meters (5-hour and weekly windows, reset time) so the UI can show what is left.

### What to copy into our own services

1. A debug switch that is free when off and that changes exactly three things: level and source location, wire capture with redaction, and per-subsystem detail.
2. The `headers_ms` / `body_ms` split on every outbound call. It separates "the provider took long to answer" from "the stream was slow", which a single duration cannot.
3. Tail-bounded recording of streamed bodies plus header redaction in the transport, not in each caller.
4. A `logs --tail --follow` command as part of the binary.
5. Duration lines for every phase a user waits through (startup, client initialisation, shutdown).

### What not to copy

- **No profiler.** `rg -i 'pprof|memprofile|SetGCPercent'` over crush's `internal/` finds nothing. Debug mode says what happened, never what it cost; §4's finding needed eBPF from outside. Our services get `net/http/pprof` on loopback (the gap in §6) so the runtime's own CPU, heap, goroutine, block and mutex profiles exist next to the eBPF view.
- **The HTTP logger reads every request body before the debug check** (`drainBody` runs first in `RoundTrip`), so a non-debug process pays a full read and copy per request. Check `Enabled()` first.
- Debug HTTP logging is all-or-nothing: every request or none. A sampled slow-request log at normal level is the missing middle.

## 6. Our own Go and Rust projects: where they stand

Fleet inventory, 2026-12-09, 348 directories under `~/projects` (script: one `rg` per column, root `go.mod` / `Cargo.toml` only).

| Signal                                                         | Go (222 projects)                      | Rust (14 projects)            |
| -------------------------------------------------------------- | -------------------------------------- | ----------------------------- |
| Imports `pprof`                                                | 20                                     | n/a                           |
| Benchmarks                                                     | 97 have none                           | 8 use criterion               |
| `default.pgo`                                                  | 0                                      | nightly-only `?`              |
| Mentions `GOAMD64`                                             | 3                                      | n/a                           |
| Mentions `GOMEMLIMIT` or `GOGC`                                | 39                                     | n/a                           |
| BuildFlow config present                                       | 104                                    | 2                             |
| Perf linters configured (`gocritic`, `perfsprint`, `prealloc`) | 205                                    | n/a                           |
| Tuned `[profile.release]`                                      | n/a                                    | 1 (monitor365)                |
| Go version                                                     | 153 on `1.27`, rest on `1.26`/`1.27.x` | edition 2021 in 13, 2024 in 1 |

BuildFlow has `test-race`, `test-coverage` and `test-compile` for Go and no benchmark step (`buildflow list providers`).

### The backlog, by leverage

1. **Make every Go service profileable** (20 of 222): pprof on a loopback admin port, Parca `scrape_configs` for heap, goroutine, block and mutex profiles. The eBPF agent covers CPU for everything; the runtime profiles cover what it cannot see.
2. **Benchmark gate** (97 of 222 have no benchmark at all): a BuildFlow step running `go test -bench . -benchmem -count=6` and `benchstat` against a stored baseline, in the nightly mode; `testing.AllocsPerRun` budgets for hot paths.
3. **Rust release profile everywhere** (13 of 14 ship the default): `lto`, `codegen-units = 1`, `debug = "line-tables-only"` so profiles and panic backtraces carry lines. monitor365's `Cargo.toml` is the reference; `CARGO_PROFILE_RELEASE_*` env in its flake is how nix sets it.
4. **PGO** (0 of 222): a `default.pgo` cut from a real CPU profile. Needs item 1, since PGO takes the runtime's profile, not an eBPF one.
5. **Runtime knobs per service** (39 of 222 mention them): `GOMEMLIMIT` near 85–90 % of the unit's `MemoryMax`; `GOGC` above 100 where a `-cpu` sweep shows GC time. [how-to-golang performance-tuning](../../../../.config/crush/skills/how-to-golang/references/performance-tuning.md) owns the method: the knee on this box is about 16 workers for bandwidth-bound work.
6. **Build flags**: `GOAMD64=v3` for x86_64-only binaries is cheap and unproven here; measure per binary with benchstat, and keep the default for aarch64 (rpi3-dns).
7. **Host-level**, from §4: gatus `pat()` on large bodies, the build tooling share, monitors left open.

## 7. Unit shapes: what transient-unit probes found (2026-12-09/10)

The first version of the module passed a units-only eval and would have failed at start on the deployed host. Transient-unit probes (`systemd-run`, the module's own sandbox properties, scratch under `/run`, no tracked file touched) found four defects before any deploy:

| Finding                                                                                                                                                                                                 | Evidence                                                                                                     | Where it is pinned                                                                                                              |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------- |
| The server exits 1 on `--analytics-opt-out` ("unknown flag"). That flag belongs to the agent, which ships anonymous usage statistics ON by default                                                      | `parca --help` at 0.29.1 has no analytics flag; the probe unit failed with status 1                          | build-time flag-contract gate (`system.extraDependencies`): every flag either unit passes must appear in that binary's `--help` |
| The server's `--storage-path` defaults to `data`, relative to its working directory, which is `/` for a system unit: the metastore would go to `/data/metastore`                                        | the first session's repo pollution (`data/metastore/*`, badger files) and `--storage-path` on `parca --help` | assertion and negative leg `server-storage-path-dropped`                                                                        |
| The agent does nothing until the store answers: five gRPC tries about 50 s apart, then exit. Its HTTP listener comes up with that connection and serves `/metrics` only (`/healthz` and `/` answer 404) | a 150 s run without a store: three tries, no listener, 143 ms CPU; with a store: `/metrics` 200, 61 KB       |                                                                                                                                 |
| The server runs under `IPAddressAllow=localhost` with `IPAddressDeny=any`, `--debuginfod-upstream-servers=` and `--profile-share-server=` empty                                                         | server active, agent delivered 320 `comm` names in 45 s under those settings                                 | assertion and negative leg `server-network-opened`                                                                              |

Measured in the same probes: a graceful stop keeps the unflushed samples (334 `comm` names still readable after a restart with no write-ahead log), so the log matters for crashes, freezes and power loss only; badger's metastore value log is a 2 GB sparse file (report allocated bytes, not `du -sb`); one merged pprof over ten minutes of the whole host is 110 KB of base64; sampling alone costs the agent about a fifth of a core on this host (15 s of CPU in 69 s with debuginfo upload switched off).

## 8. Limits of this research

- Trial windows were minutes to tens of minutes on a host with 5+ parallel sessions. Steady-state debuginfo churn after the first census is not separated from census catch-up; `parca_debuginfo_build_ids` answers it after a few days.
- No profile of a Rust service under load was taken (monitor365 idled at 0.7 % of a core).
- The crush rendering hypotheses in §4 are untested.

## 9. Sources

- Parca: `gh api repos/parca-dev/parca/contents/<path>?ref=v0.29.1` for `parca.yaml`, `pkg/config/config.go`, `pkg/server/server.go`, `pkg/profile/profile.go`, `proto/parca/query/v1alpha1/query.proto`.
- parca-agent: `gh api repos/parca-dev/parca-agent/readme` (v0.52.0 line), `parca-agent --help` of the nixpkgs 0.49.1 binary, issue #3290 via `gh search issues`.
- crush: source clone at `~/.cache/perf-eval/crush-src`, files named in §5.
- Live trials: `~/.cache/perf-eval/parca-trial/*.log`, `~/.cache/perf-eval/live/`.
- Fleet inventory: `~/.cache/perf-eval/inventory/{go,rust}.tsv`, script `~/.cache/perf-eval/inventory.sh`.
- Unit-shape probes (§7): transient units on evo-x2, scratch scripts `~/.cache/perf-eval/probe/run{2,3}.sh` and their logs (not in the repo).
