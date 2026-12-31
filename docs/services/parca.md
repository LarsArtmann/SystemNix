# Parca (continuous profiling: eBPF CPU samples for the whole host)

**Module:** `modules/nixos/services/parca.nix` (`services.parca`, enabled in `platforms/nixos/system/configuration.nix`)
**Package:** nixpkgs `parca` 0.29.1 and `parca-agent` 0.49.1 (the locked nixpkgs)
**Listen:** `127.0.0.1:8115` (server: UI, REST gateway, gRPC; `lib/ports.nix` `parca`), `127.0.0.1:8116` (agent `/metrics`; `parca-agent`)
**Web:** `https://parca.home.lan` (Layer 2: oauth2-proxy forward-auth, LAN bypass)
**State:** `/var/lib/parca` is the hot-db subvolume `hot/parca` (`services.hot-db.entries.parca`, Samsung, nodatacow)
**Research:** [../research/2026-12-09_ebpf-continuous-profiling-parca-trial.md](../research/2026-12-09_ebpf-continuous-profiling-parca-trial.md)

## What it is and why

SigNoz holds traces, metrics and logs and has no profiling at its locked revision. Parca closes that gap: parca-agent loads an eBPF program that samples every CPU 19 times a second (kernel and user stacks, every process, nothing instrumented) and streams the samples to the Parca server, which stores them and serves flamegraphs over any time window.

It answers "where does the CPU time of X go" for anything on the host and "who burns the CPU" for the host. First results are in the research note: crush sessions drawing the terminal, gatus spending 80 % of its CPU in glob matching.

## Units

| Unit                                           | Runs as                      | Role                                                                                                                                                                                                                                                                                                                       |
| ---------------------------------------------- | ---------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `parca.service`                                | `parca` (static system user) | Profile store, DWARF extraction for symbolization, UI, query API. `RequiresMountsFor=/var/lib/parca` through `StateDirectory`, `ConditionPathIsMountPoint` from hot-db: on a detached Samsung it fails closed instead of writing to the QLC root. Loopback-only network (`IPAddressDeny=any`, `IPAddressAllow=localhost`). |
| `parca-agent.service`                          | `root`                       | eBPF sampler. `requires` and `partOf` the server: no server, nothing to deliver to, the agent stops with it.                                                                                                                                                                                                               |
| `parca-metrics.service` (timer, 5 min)         | `parca`                      | Textfile collector `scripts/parca-metrics.sh`: freshness and storage gauges.                                                                                                                                                                                                                                               |
| `parca-debuginfo-prune.service` (timer, daily) | `parca`                      | Deletes stored debuginfo objects older than `services.parca.debuginfoRetentionDays` (default 14).                                                                                                                                                                                                                          |

The agent is the one privileged unit. Its sandbox differs from `harden {}` in exactly four places, each proven necessary by a transient-unit trial (2026-12-09):

- `CapabilityBoundingSet = CAP_SYS_ADMIN CAP_BPF CAP_PERFMON CAP_SYS_RESOURCE CAP_IPC_LOCK CAP_SYSLOG`
- `ProtectKernelTunables = false`: it makes `/proc/kallsyms` unreadable; the agent exits 2 with "open /proc/kallsyms: permission denied".
- `ProtectKernelLogs = false`: it removes `CAP_SYSLOG`, and kallsyms then answers with zeroed addresses ("unable to read kallsyms addresses - check capabilities").
- `ProtectHome = false`: dev builds under `/home` are profiled too.

`LogFilterPatterns=~key too big for map` drops the one error line parca-agent 0.49.1 prints for many binaries on this kernel (upstream [parca-agent#3290](https://github.com/parca-dev/parca-agent/issues/3290), open). Profiles are not affected: Go and Rust unwind through frame pointers.

### What keeps the next version bump from breaking it

Both binaries take flags whose set changes between releases, and a wrong flag is a unit that exits at start. Four contracts are pinned; each has negative legs in `scripts/negative-test-lints.sh`, group `parca`:

- **Flag contract (build-time gate, `system.extraDependencies`):** every flag either unit passes must appear in that binary's own `--help`. Found by a transient-unit probe: the server exits 1 on `--analytics-opt-out`, which only the agent knows.
- **Agent sandbox:** the three settings above are assertions in `parca.nix`.
- **Server storage path:** the server's default `--storage-path` is `data`, resolved against its working directory, which is `/` for a system unit. The module passes `--storage-path=/var/lib/parca`.
- **Server network:** `IPAddressDeny=any` with `IPAddressAllow=localhost`. The server looks up debuginfo locally only (`--debuginfod-upstream-servers=` empty) and profile sharing is off (`--profile-share-server=` empty).

## How to use it

**UI:** `https://parca.home.lan`. Pick a time range, filter by `comm` (the kernel's 15-character process name, `monitor365-serv` for `monitor365-server`), read the flamegraph. The "compare" view puts two ranges side by side.

**One command, no UI:** who is on CPU right now (bpftrace, also installed):

```bash
sudo timeout -s INT 60 bpftrace -q -e 'profile:hz:49 { @[comm] = count(); }'
```

**Query API** (loopback; the `:delta` suffix on the profile type is required, without it the answer is an empty profile and HTTP 200):

```bash
curl -sG http://127.0.0.1:8115/api/profiles/query \
  --data-urlencode 'mode=MODE_MERGE' \
  --data-urlencode 'merge.query=parca_agent:samples:count:cpu:nanoseconds:delta{comm="crush"}' \
  --data-urlencode 'merge.start=2026-12-09T12:00:00Z' \
  --data-urlencode 'merge.end=2026-12-09T13:00:00Z' \
  --data-urlencode 'reportType=REPORT_TYPE_PPROF' \
  | jq -r .pprof | base64 -d > crush.pb.gz
go tool pprof -top -nodecount=30 crush.pb.gz
go tool pprof -http=127.0.0.1:0 crush.pb.gz   # local pprof UI with flamegraph
```

Process names and profile types: `curl -s http://127.0.0.1:8115/api/profiles/labels/comm/values` and `/api/profiles/types` (pass `start` and `end` as RFC 3339 to narrow the window). In a script take the port from `/etc/systemnix/integration-manifest.json` (`.ports.parca`), never from this page.

## Storage

Everything lives in `/var/lib/parca` on the hot tier:

| Path                  | Holds                                          | Gauge                                                              |
| --------------------- | ---------------------------------------------- | ------------------------------------------------------------------ |
| `bucket/blocks`       | profile blocks (parquet)                       | `parca_state_bytes{kind="blocks"}`                                 |
| `bucket/debuginfo`    | DWARF objects the agent uploaded               | `parca_state_bytes{kind="debuginfo"}`, `parca_debuginfo_build_ids` |
| `debuginfo-cache`     | the server's extracted copies of those objects | (same growth as `debuginfo`)                                       |
| `metastore`           | label index (badger)                           | `parca_state_bytes{kind="metastore"}`                              |
| `databases/parca/wal` | write-ahead log of samples not yet in a block  | `parca_state_bytes{kind="wal"}`                                    |

- **First start is a census.** The agent reads every mapped executable: about 1650 build IDs, 3.7 GB of debuginfo objects and 2.2 GB of extracted cache on evo-x2, written over roughly 20 minutes at `uploadParallelism = 4`. Afterwards only binaries it has not seen are uploaded.
- **Write-ahead log (`writeAheadLog`, on).** Samples reach a block only when the server's active memory fills or it stops. A graceful stop flushes (a deploy loses nothing); a freeze, a power loss or `SIGKILL` loses everything unflushed unless the log is on. With the log on, the directory grows to about 64 MB (`--storage-snapshot-trigger-size`, a quarter of `storageActiveMemory`), is compacted into a block and starts over.
- **No retention for profile blocks.** Parca 0.29 exposes none (`pkg/config/config.go` at `v0.29.1`: `object_storage` and `scrape_configs` only). `parca_state_bytes{kind="blocks"}` is the gauge; 21 MB were written in a 20-minute trial.
- **Debuginfo is pruned by age.** A binary still running after its object was deleted is uploaded again when the agent next sees it.
- **Reset:** `sudo systemctl stop parca-agent parca`, delete `/var/lib/parca/bucket`, `metastore` and `databases`, start both. History is lost, nothing else is: the store is derived data.

## Monitoring

- Gatus "Parca" (`/healthz`), "Parca Profile API" (`/api/profiles/types` must name `parca_agent`) and "Parca Agent" (`http://127.0.0.1:8116/metrics` must contain `parca_agent_num_cpu`), declared in the registry entry. The third one exists because the first two keep passing while the agent is dead: a stored profile type outlives its producer.
- `parca_profile_fresh{window="10m"}`: 1 while the server holds process labels for the last 10 minutes. The "Parca Profiles Stale" rule fires on 0 and on an absent series. This is the gauge that catches a sampling stack that stopped sampling, which looks exactly like a quiet host. (The rule's query is `(1 - parca_profile_fresh) or absent(parca_profile_fresh)` since 2026-12-18. Until then it read `parca_profile_fresh < 1`, and a comparison keeps the metric's own value: a blind host gave the rule a 0, which its threshold of 1 never reached, so only the absent branch could fire. Read on the live engine with the same operator: `hydra_builds_unfinished < 1` answered thirteen points of 0 for a metric that is 0.)
- `parca_state_bytes{kind=...}` and `parca_debuginfo_build_ids`: growth of the store. On a host that builds all day, watch the debuginfo series for a week before deciding a budget.
- system-health watches both units (`parca` through the registry entry, `parca-agent` through `extraMonitoredServices`); post-deploy §28 probes the three endpoints.

## Traps

- **The agent does nothing until the store answers.** It tries the gRPC connection five times about 50 seconds apart, then exits; `Restart=always` starts it again. Its HTTP listener comes up with that connection, so "Parca Agent" reads down for up to a minute after a server restart.
- **The agent serves `/metrics` only.** `/healthz` and `/` answer 404.
- **The server has no analytics flags.** `--analytics-opt-out` and `--telemetry-disable-panic-reporting` belong to the agent, which ships anonymous usage statistics ON by default; on the server the first one is "unknown flag" and exit 1.
- **An empty profile with HTTP 200** means the profile type lacks `:delta`, or the window has no data. Check `/api/profiles/types` first.
- **The REST fields `total` and `filtered` are not sample counts** (both read `0` on a profile with thousands of samples). Sum the pprof file.
- **`comm` is 15 characters.** Query `monitor365-serv`, not `monitor365-server`.
- **Debuginfo is roughly twice its upload size on disk** (object plus extracted cache). Both sit in the state directory.
- **Never `DynamicUser` for the server.** systemd would replace `/var/lib/parca` with a symlink, and that path is the hot-db mountpoint (the 2026-12-01 emergency-boot class).
- **Ephemeral binaries under `/tmp`** (Go test builds) are sampled but not symbolized: the agent's `/tmp` is private, which also keeps test binaries out of the debuginfo store.
- **`du -sb` overstates the metastore** (badger's value log is a sparse file with a 2 GB apparent size); the collector reports allocated bytes (`du -s -B1`).
- **A transient-unit probe of these units cannot live under `/tmp` or `/var/tmp`:** `PrivateTmp=yes` hides both from inside the sandbox and a `ReadWritePaths` there fails the unit at `NAMESPACE` (exit 226). Use `/run`.

## Verify by hand

```bash
systemctl is-active parca parca-agent
readlink -f /var/lib/parca && findmnt -T /var/lib/parca -o SOURCE,TARGET   # a /dev/...[/hot/parca] line
curl -s http://127.0.0.1:8115/healthz; echo
curl -s http://127.0.0.1:8115/api/profiles/types                            # names parca_agent
curl -s http://127.0.0.1:8116/metrics | grep -c '^parca_agent_num_cpu'      # 1
journalctl -u parca-agent -n 20 --no-pager                                    # no kallsyms error
grep -h '^parca_' /var/lib/prometheus-node-exporter/textfile_collectors/parca.prom
```

## Rollback

`services.parca.enable = false` and deploy removes both units, the timers and the vHost. `/var/lib/parca` stays until the hot-db entry is removed and the subvolume deleted by hand (`sudo btrfs subvolume delete /mnt/hot/hot/parca`).
