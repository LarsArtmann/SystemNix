# SystemNix Roadmap

_Long-term direction and raw ideas not yet refined into actionable tasks._

**Updated:** 2026-10-24 (docs-health corpus closeout M5: Theme-1 staleness — Samsung migration row marked SHIPPED (doctrine-C not XFS), boot-mirror noted as the shipped shutdown option, /data row + firewall/rocm/attic rows de-Dockerized (Docker removed 2026-10-08), voice-agents row RESOLVED, ttmPagesLimit framing aligned to the settled GTT-first doctrine) (previous: 2026-10-18 (docs-health AUDIT: status-corpus annotate+archive sweep — no raw-idea surface change; all harvests routed to TODO libraries, not here) (previous: 2026-10-09 (systemd-appd desktop-sandboxing watch linked in Theme 3 — review + upstream watch row landed) (previous: 2026-10-06 (docs-health AUDIT: verified current — no content drift; queue prune pass executed in TODO_LIST/CHANGELOG) (previous: 2026-09-24 06:45 (window closeout: offsite-borg guard stack verified complete — drill fixture, §13/§16 smoke fixtures + positive-render eval check landed; the Theme-1 off-site row's pre-go-live list refreshed: restore drill + deploy smokes DONE, VM test + recovery-copy policy remain) (previous: 2026-09-23 02:01 (window closeout: off-site backup IMPLEMENTED dormant — trigger language refreshed; restic idea trigger now the first nightly runs post system-796) (previous: 2026-09-22 05:07 (docs-health window closeout: restic single-source-of-truth idea added to Theme 1) (previous: 2026-09-19 13:40 (docs-health pass: AppArmor + disabled-service duplicate bullets merged — AppArmor rejection reason corrected to the paepckehh profile-fit verdict; stale VM-test counts 11→43) (previous: 2026-09-14 18:30 docs-health AUDIT pass: added the IO-telemetry + agent-session IO ideas from the freeze-4 window; Zone 7 episodic-IO guard idea; offsite Borg leg decided — moved to TODO implementation)

For short-term actionable work, see [TODO_LIST.md](./TODO_LIST.md). For current feature status, see [FEATURES.md](./FEATURES.md).

---

## Theme 1: Reliability & Resilience

- **Proper `@home` subvolume layout** (graduated from TODO P7 2026-09-19) — one day; migration window + hardware-configuration + btrbk together
- **NVMe drive replacement evaluation** (graduated from TODO P7 2026-09-19) — 58+ unsafe shutdowns; TLC replacement / RAID1 `/data` / UPS
- **Forgejo mirror git-fsck integrity sweep** (idea, 2026-10-16) — 30+ upstream-deleted frozen archives are the ONLY remaining copies; the weekly restore drill samples 5 repos from the newest dump/subvol, but nothing fscks all ~470 mirrors. Shape: rolling `git fsck --connectivity-only` sweep (a slice per night, full fleet per week) emitting a `forgejo_mirror_fsck_failures` textfile gauge + Gatus check; rides a forgejo-scripts maintenance wave. Detects object-graph rot that btrfs scrub cannot (scrub covers blocks, not refs/indices). **Owner decision pending (surfaced 2026-10-24, `2026-09-18_16-45` §2): frozen archives keep-all (current default) or prune** — the answer sizes the fsck fleet
- **rclone live-mirror of Google Drive (racedriver8k) — fidelity upgrade over the Takeout-only Drive ingest (owner-directed 2026-11-11)** — the account-retirement pipeline ([plan](docs/planning/2026-11-11_09-30_google-takeout-retirement-pipeline.md)) ingests Drive from the Takeout zips (mtime loss + no shared-with-me, both on record in the plan's Decisions); the `services.google-sync` go-live (runbook: [docs/services/google-sync.md](docs/services/google-sync.md)) can run ANY TIME before the account is deleted to restore mtimes + capture the shared-with-me forest into `/mnt/pool/backups/google-drive` — it does not gate the retirement pipeline

The system has been hardened through multiple crash cycles. The root cause chain is now well-understood: QLC NAND SLC cache exhaustion → I/O queue → kernel freeze → WDT reset, compounded by systemd-oomd killing critical services (nix-daemon, PMA) during memory pressure bursts. Mitigations deployed: daily fstrim, `commit=300`, BFQ I/O priority tiers, `ManagedOOMPreference=omit` on critical services, memory.events monitoring. Remaining work:

- **Off-site backup** — **pool safety net is LIVE (2026-08-17):** btrbk root+data sends + every application backup (forgejo, pocket-id, immich, twenty, paperless) land on the 2×16 TB BTRFS mirror — the single-NVMe risk is closed. The 3rd, OFF-SITE copy is **DECIDED (2026-09-11): Hetzner StorageBox BX11 + BorgBackup** (repokey-blake2, port 23; rejected: Google Photos/Drive — `google-sync` DORMANT + mirrors live data not snapshots — and sdf vault rotation — drive FROZEN, unbounded RPO). Rationale + blueprint: `docs/research/hetzner-storagebox-borgbackup.md`. IMPLEMENTED 2026-09-22 — deployed DORMANT (`services.offsite-borg.enable = false`, system-796); go-live is owner-gated on the StorageBox hostname/username + host-key pin; agent-side pre-go-live work is DONE as of 2026-09-24 (restore drill + drill fixture, §13/§16 deploy-smoke fixtures, positive-render eval guard, runbook accuracy pass) — remaining before flip: `backup.nix` VM test, recovery-copy policy decision, EIO `/data` inode repair-vs-exclude (runbook: `docs/services/offsite-borg.md`)
- **Restic as the single source of truth for app-dump retention (idea, 2026-09-22)** — IF the restic-app-dumps repo proves itself after ≥3 nightly runs (dedup ratio measured, restore smoke green), evaluate replacing the per-service 14d file-retention rotations with restic-managed retention; until measured, the two layers coexist deliberately (per-service freshness rows stay the tripwire). Trigger: first nightly runs landed (system-796, 2026-09-22); proof chain = TODO_LIST restic item
- **Reduce unsafe shutdowns** — 58+ unsafe shutdowns from WDT resets. This is the ROOT CAUSE of data corruption. Remaining options: UPS, WDT timeout tuning, oomd threshold adjustment. (The dedicated-second-boot-disk option SHIPPED as the Samsung boot-mirror — live boot drive since 2026-10-15.) The three kernel freezes of 2026-08-22/24/31 were scheduler LIVELOCKS (WDT, softlockup detectors and kdump were ALL armed and NONE fired — the class pets the watchdog "eventually"); prevention lives in the layered guard/sev1/stability stack, never in-kernel detection
- ~~**Samsung 1TB migration (ratified 2026-08-31)**~~ SHIPPED — `/nix` lives on the Samsung (BTRFS `tlc`, `noatime,compress=zstd`, flip live 2026-09-07, old `@nix` deleted 2026-09-20); the hot tier ships as doctrine-C `+C` subvols (NOT the originally-debated XFS — decided 2026-08-31, see `docs/planning/archived/2026-08-31_samsung-role-assignment-first-principles.md`); boot-mirror ESP live since 2026-10-15. The trailing "docker data-root off QLC" end-state is MOOT — Docker was removed entirely 2026-10-08
- **BTRFS `/data` subvolume migration** — `/data` is BTRFS toplevel (subvolid=5). Migration to `@data` would enable separate CoW semantics
- **Snapshot-drop cleanup for big tree churn (Btrfs-at-Facebook pattern, noted 2026-09-05)** — Facebook's build farm replaced 2-10-min "delete huge checkout trees" with snapshot-on-entry / drop-subvolume-on-exit (near-instant, reclaimed by a background worker) and cut build-machine capacity by a third. Local candidates IF cleanup ever becomes I/O-painful: VM-test scratch dirs, heavy build checkouts, `/mnt/buildcache` rust targets (needs the deferred buildcache btrfs+zstd conversion first — TODO P2). NOT actionable today: buildcache-gc completes in minutes and Nix-store churn already avoids snapshot pinning via `@nix`
- **`/data` rename + model-root consolidation (user idea 2026-09-05)** — `/data` holds ONLY redownloadable bulk (ai 291G + models 210G + llamacpp 92G + Steam 106G + the DORMANT `/data/docker` residue ~15.5G awaiting owner reclaim — Docker was removed 2026-10-08); the sole stateful data is Steam `compatdata` (2.5 G, 3 Proton prefixes — CS2 is cloud-only; NFS Hot Pursuit Remastered has confirmed LOCAL save paths under `pfx/.../Documents` + `Saved Games`; NFS HPRE/Upload Labs cloud status unverified) — so the broken `/data` btrbk send is nearly irrelevant data-wise (the P0 item is about the corruption itself, not backup value). Rename the mountpoint to a truth-in-advertising name (e.g. `/redownloadable`) and consolidate the THREE scattered model roots into one dedicated folder (`/data/ai/models` is canonical per ai-models.nix; absorb `/data/models` ad-hoc diffusion/video models + `/data/llamacpp-models` GGUFs), carving out a backed-up `saves/` set (compatdata) from the redownloadable bulk first — that is what makes the name honest. Config touchpoints: hardware-configuration.nix, snapshots.nix (btrbk-data volume + tmpfiles + RequiresMountsFor), ai-models.nix, fastflowlm.nix + llama-rag.nix modelDir defaults, home.nix (Jan symlink), gatus alert texts; runtime steps: Steam library re-add, model-path migrations (same-fs renames = instant). Coordinate with the `/data` EIO repair (P0)
- **io.latency pilot for interactive cgroups (research note, LWN 824855 2026-09-06)** — io.cost/io.latency are Btrfs-only cgroup writeback controllers (mutually exclusive with BFQ, which we run); io.latency sets measured-latency hard targets per cgroup, io.cost a work-conserving cost model. Verdict for this box: QLC SLC-cache bimodality (fast cache hits vs ~253 ms direct writes) defeats io.cost model calibration — **io.latency is the only viable pilot** (never io.cost on this hardware), via `IODeviceLatencyTargetSec=` on interactive cgroups (sshd/user slices). TRIGGER: freeze-class recurrence post-Samsung migration. Reference: https://lwn.net/Articles/824855/ (also the source for the snapshot-drop pattern above and the csum-error trust policy)
- **Crash-loop circuit breaker** — crash-loop DETECTION metrics are live (`system_service_start_limit_hit`, restart-churn) — auto-remediation/reset-failed is the remaining gap. New idea (freeze #3, 2026-08-31): boot-time catch-up stampede control — after multi-day outages every Persistent timer + scrub + dump fires in the same minute; stagger catch-ups or add a boot IO-admission gate
- **Continuous per-unit IO telemetry (freeze-4 idea, 2026-09-14)** — `systemd-run --property=IOAccounting=1` + io.stat sampled by a textfile collector so "who is reading the QLC" is a metric query, not a forensics bundle; pairs with `io-psi-forensics.sh` (event-driven) as the continuous half. Trigger: next Zone 6 storm cycle with unattributed load
- **Guard Zone 7 — episodic IO bucket (idea only, 2026-09-14)** — a leaky-bucket zone for io-pressure avg10 spikes (the Zone 5 analogue for IO), IF live telemetry shows the episodic shape exists; do NOT build preemptively — calibrate from real `io-psi-forensics` data first
- **One-timeline diagnosis view (freeze-4 idea)** — SigNoz dashboard overlaying io/memory PSI + guard trip counters + deploy markers on one time axis; the 2026-09-14 freeze forensics would have been a 2-minute read
- **Agent-session IO admission (freeze-4 idea)** — 4-5 concurrent crush sessions each churn their QLC-root DBs at desktop IO priority; consider demoting batch/parallel agent sessions to a background ioTier (the wrapper is BE/3 "desktop" — fine interactively, wrong for a 5-session storm). Structural fix is the crush-DB-off-QLC migration (TODO P1); this is the priority half
- **disko at the already-deferred reinstall** — GEOMETRY SPEC LANDED 2026-09-14/23 (`disko/samsung-tlc.nix` + eval guard + VM rehearsal, runbook `docs/services/disko.md`); still deferred: the nixos-anywhere/autoinstaller path and the reinstall trigger itself (owner decision)
- **rpi3-dns next steps (host provisioned and live since 2026-12-05)**: raw direction, not queue work. Power first (at least 4 resets with unknown cause, PSU or cable suspected, "Undervoltage detected!" at every boot), then the .53 failover drill (force VRRP to the Pi and back, dig parity from a LAN client), reset forensics (pstore or journal forwarding to evo-x2; the Pi's own journal truncates across unclean shutdowns), and Gatus/SigNoz monitoring once power is fixed. Desktop stage 1 (niri) runs but the picture is unverified (vc4 has no GLES 3, renderer fell back). DMS (stage 2) on the Pi only if its measured RAM footprint fits beside dnsblockd's 768M cap
- **Auditd enablement** — blocked on NixOS 26.05 bug #483085
- **GPUActive memory pressure** — `system-health.nix` collects GPUActive metrics and alerts at 60G threshold. TTM `page_pool_size` reduced from 112 GiB to 24 GiB. `ttm.pages_limit` stays at the deliberate 120G ~96% oversubscription (GTT-first doctrine, settled 2026-09-05 — see AGENTS GPU section before touching it)

---

## Theme 2: Security Hardening

- **AppArmor enablement** (graduated from TODO P7 2026-09-19) — commented out in security-hardening.nix (`mkDefault false`); rejected in the 2026-09-10 paepckehh hardening adoption as wrong for this box's state-heavy, debug-heavy profile (confining unconfined processes fights the debug/forensics workflow) — revisit only with a targeted profile set

- **Firewall deny-by-default** — NixOS currently allows all inbound. Transition to explicit allowlist
- **Bind Immich to localhost** — currently on `0.0.0.0` with `openFirewall`. Caddy already reverse-proxies
- **Remove legacy ssh-rsa** from accepted algorithm (kept for macOS client compat — evaluate dropping)
- **Monitor365 agent→server auth** — no authentication, anyone on LAN can POST data

---

## Theme 3: Desktop Experience

- **Niri blur** — Desktop Renaissance v3 added terminal transparency but niri's HM module lacks a `blur {}` option. Transparent terminals without blur are hard to read. Options: raw KDL config, wait for niri-flake, or drop transparency
- **Smart-audio per-app routing** — current daemon moves ALL audio on focus change (default sink). True per-app routing (matching PipeWire stream PIDs to niri window PIDs) would only move the focused window's audio. Also: manual-override cooldown, DMS output widget
- **systemd-appd — per-app identity/permissions for native desktop apps (researched 2026-10-09, NOT scheduled, WATCH)** — upstream draft (systemd PR #43885, v263 target): Varlink `io.systemd.AppInstance` + PID 1 `user.app_id` cgroup xattr — the plumbing layer for Flatpak-Next/2.0 per-app sandboxing that would ALSO cover natively-packaged (nix/HM) apps launched as `app-*` units, closing today's NixOS-desktop gap (native = unsandboxed, sandboxed = Flatpak). Not an installer/container runtime. Unmerged draft, unreleased (evo-x2 on systemd 261.3, latest v262), zero nixpkgs packaging, zero consumers. **Revisit triggers:** release ≥ v263, nixpkgs ships it, or PipeWire/portals consume the interface. Full PRO/CONTRA review: [docs/research/2026-10-09_systemd-appd-review.md](./docs/research/2026-10-09_systemd-appd-review.md) (watch row: [docs/todo/upstream.md](./docs/todo/upstream.md))
- **ZFS era CLOSED (2026-08-16)** — the 2×16 TB external ZFS mirror (`datapool`) was forensically extracted (373,491/373,491 files verified, zero user media), DESTROYED, and rebuilt as the BTRFS RAID1 backup pool (`/mnt/pool`). Native-ZFS-on-host experiment is moot. Remaining: retire the stale ZFS-VM scripts/workflow remnants (TODO_LIST)
- **Connection notices on the desktop** (idea, 2026-10-03, from iNiR's `connections` IPC target) — plug/unplug events as DMS notifications: displays (DP-2 hotplug), USB devices by name, drives + memory cards, charger. We already route display events into smart-audio silently; a small niri-event/udev watcher → `dms notify` would make every hotplug visible. Gauge value after the DP-2 reconnect workflow is stable
- **Frame-pacing + surface-audit instrumentation for our QML surfaces** (idea, 2026-10-03, from iNiR's `dev` IPC target) — iNiR can `dev meter` a surface (frame gaps: mean/p95/worst/>20ms/>50ms) and `dev audit` navigate lazy surfaces while attributing new QML warnings to the surface that triggered them. Our dms-plugins have zero UI testability; a minimal frame-gap meter or warning-attribution harness would make QML plugin regressions measurable. No concrete vehicle yet — revisit when the plugin family grows or the next QML bug hunt hurts
- **SearXNG streaming results** — User wants progressive rendering (stream results as engines respond), not the current "wait for all engines" model. Options: SearXNG fork with SSE endpoint, Go/Rust streaming proxy, or Caddy `flush_buffers -1`
- **Darwin Home Manager parity** — macOS HM config is minimal (no terminal, editor, theme parity). Blocked by 256GB disk constraint
- **Disabled service triage** (graduated from TODO P7 2026-09-19; per-service dispositions): voice-agents KEEP disabled (LiveKit + Whisper needs GPU resource planning); monitor365 KEEP disabled (private wireguard-collector crate unbuildable — re-enable needs an owner decision, item in docs/todo/services.md); minecraft decided KEEP 2026-09-15 (server seasonal, Prism client stays); photomap REMOVED 2026-07-04 (module, port, image all cleaned); DiscordSync reactivated (go-cqrs-lite v3; GCS attachment backup via opt-in `gcsBucket`)

---

## Theme 4: Architecture & Code Quality

- **Darwin HM parity** (graduated from TODO P7 2026-09-19) — disk constrained (256GB SSD 90-95% full); minimal HM config by design

- **Split large modules** — signoz.nix split (943→511L), forgejo.nix split (725→353L). Monitor365 restructured (716L→151L). Remaining candidates: `configuration.nix` is the largest unsplit file
- **Extract dnsblockd** — ~930 lines of production Go embedded in the Nix config. Candidate for standalone repo (see `docs/planning/archived/2026-05-03_02-52_extract-dnsblockd-from-systemnix.md`)
- **Typed NixOS module options** — many modules use `mkEnableOption` only. Add typed options for ports, paths, timeouts → enables validation and testing
- **dnsblockd category enum** — categories are stringly-typed (10 hardcoded strings). Define Go enum type
- **Deploy pipeline reliability** — PMA auto-commit daemon runs unscoped `nix flake update` which triggers the recurring nixpkgs tarball regression. 4-layer defense deployed. Registry override needs reboot to activate
- **Regression test coverage** — VM test infrastructure exists (`tests/`, 43 tests). Expand to cover: DynamicUser + sops mismatch, deploy.sh start-limit reset, `writeShellApplication` pipefail patterns, StartLimitBurst placement audit
- **Unified readiness gates** — `mkOidcGate`/`mkDnsGate` cover OIDC + DNS probing; a generalized `mkReadinessGate { type = "http"|"dns"|"tcp" }` would also cover DiscordSync's external-HTTP probe and service-to-service health probes
- **Derive `dns-local.nix` subdomains from the integration registry** — `services.integration.*.subdomain` declarations already exist per service (health-dashboard is the worked example); generating the local DNS zone from the registry deletes the two-file split-brain class (subdomain declared but DNS record forgotten) entirely instead of asserting it at eval time. Fleet-level design change; touches dnsblockd's zone consumption. **Source:** docs/status/2026-09-19_19-17_health-home-lan-federation-hub-build.md §f.30
- **Single-source the mail sender-domain literal** (idea, 2026-11-24) — `larsartmann.cloud` is hand-copied as sender identity across 8 service modules (mail-relay.nix:200 `noreply@`, immich.nix:141 `immich@`, geometrikks, oauth2-proxy, netbird, nix-email, cv, monitor365): one surface updated without the others is a silent sender-identity split-brain seed, with zero current failure. Shape: one shared `mail-relay.senderDomain` option (or lib constant) every mailer consumes. Refactor-grade, no trigger. **Source:** docs/status/2026-11-24_00-07_immich-admin-settings-week-later-status.md §f.29
- **Observability backend migration (SigNoz → VM ecosystem)** — Researched 2026-08-18, NOT scheduled. Verdict: keep SigNoz today (pain already paid, 2.5 GiB of 94 GiB). Target stack when triggered: VictoriaMetrics + VictoriaLogs + Tempo + Grafana (all stock nixpkgs modules, <1 GiB total) — or VictoriaTraces replacing Tempo+Grafana if it hits v1.0 stable first. **Revisit triggers:** VictoriaTraces v1.0, a NEW SigNoz/ClickHouse incident class, ClickHouse resource pressure, or wanting Grafana for other reasons. Full analysis + migration sketch: `docs/research/observability-signoz-to-victoriametrics.md`
- **Real OTel instrumentation for own Go services** — overview and PMA carry `OTEL_EXPORTER_OTLP_ENDPOINT` but ship ZERO spans (never instrumented upstream; the env var is a documented noop). Either add otel SDK spans upstream or drop the pretense + audit the expectations registry — and add phantom-telemetry detection (alert when a registered exporter goes span-silent). Applies to every future own-service integration: wired ≠ instrumented (`docs/status/2026-08-18_02-38_otel-coverage-audit-buildflow-overview-pma.md`)

---

## Theme 5: Upstream Contributions

Items that benefit the broader Nix ecosystem:

- **nixpkgs PRs**: `aw-watcher-utilization` poetry-core migration, `valkey`/`aiocache` test fixes, `taskwarrior3` build flags, Kitty GC resilience patch, KeePassXC Chromium manifests
- **Home Manager PRs**: ActivityWatch Wayland watcher deps, ActivityWatch theme option, Darwin user definition requirement (#6036)
- **Third-party**: `jscpd` lockfile publishing, XRT boost 1.87+ compat for `nix-amd-npu`, direnv caching pattern (fish-native mtime gate, GC root optimization), wf-recorder FFmpeg 7 compat, hermes-agent `py-modules` fix
- **LarsArtmann apps**: dnsblockd OTEL cardinality leak, Monitor365 DuckDB pool deadlock root cause, DiscordSync chattr ExecStartPre, PMA daemon broken flake.lock commits, Hermes directory auto-creation, browser-history `CheckpointStore` + `expires_at` reaper + registration-lock release, cqrs-htmx import-path gating, BuildFlow pre-commit devShell binaries, picoclaw modernc bump, golangci-lint-auto-configure vendoring

Detailed tasks live in [docs/todo/upstream.md](./docs/todo/upstream.md); the dispatch queue is [TODO_LIST.md](./TODO_LIST.md).

---

## Theme 6: AI/ML Workloads

- **Jan llama-server respawn** — spawns new `llama-server` every 1-3 min (~1.2GB each). Not a systemd service, no cgroup limits. Needs investigation
- ~~**Voice agents** — LiveKit + Whisper Docker pipeline disabled~~ RESOLVED — Docker (and the disabled voice-agents compose module) was removed entirely 2026-10-08; re-introduction would be a fresh design under any future container runtime
- **NPU utilization** — AMD XDNA 2 (50 TOPS): FastFlowLM + Qwen3.6-35B-A3B systemd-managed on it since 2026-08-17 (socket-activated `Accept=true` + socat bridge, idle TTL — the fragile hand-started era is over). Remaining exploration: ONNX Runtime / Ryzen AI SDK for small-model offloading beyond the LLM slot
- **Shared `services.rocm-gpu` module** — every GPU consumer hand-merges `rocmEnv // {}` (gpu-python got it, llama-rag gets it, interactive shells get it via session vars — but each wiring is manual). A module with `options.services.<x>.rocm = true` that auto-injects `HSA_OVERRIDE_GFX_VERSION`/`HSA_ENABLE_SDMA`, the ROCm `LD_LIBRARY_PATH`, and the `render`/`video` groups makes the class structurally impossible (suggested 2026-04-04, still open; `docs/status/2026-08-18_17-42_llama-server-vram-fix-rocm-session-vars.md` §C.5)
- **Local AI vision models** — file-and-image-renamer can use local llama.cpp provider. Pull vision-capable GGUF model, test on Radeon 8060S via ROCm
- **Attic cache for AI closures** — llama-cpp/ROCm and other AI package closures are large (30+ min builds). Attic cache should serve these once configured

---

## Theme 7: Binary Cache & CI

- **Attic cache production hardening** — Attic module deployed but cache not yet created. After creating cache + CI token, expand to all LarsArtmann Go repos
- **Forgejo Actions CI expansion** — Monitor365 CI workflow is the first consumer. Expand to other LarsArtmann repos
- **VM test CI integration** — 43 VM tests exist. Wire into `.github/workflows/nix-check.yml` `vm-tests` job

---

## Theme 8: Service-integration horizons

Long-horizon capabilities that are deliberately NOT queue work: each needs an owner decision or an upstream landing first. Harvested from the 2026-10-28 dnsblockd architecture review (`docs/architecture-understanding/2026-10-28_10-18_dnsblockd-integration.html`).

- **One schema per service** — the general principle behind the dnsblockd finding: when an upstream LarsArtmann flake ships `nixosModules`, the consumer should own ONLY SystemNix layers (secrets, gates, IO tier, alerting, ports, registry entry) and let upstream own keys, types, defaults, assertions, and VM tests. Every hand-rolled render block is a second schema that drifts silently. Audit the tree for other wrappers with a 50+ key render block
- **dnsblockd gateway mode (ADR-0011)** — DNS-trust content interception, ability shipped upstream and unreachable from Nix today. Needs: upstream owner answers T366 (may the NixOS module touch the host firewall) + T367 (quiet-window bench) and the LarsArtmann/dnsblockd#24 G3 content-inspection design. Production posture change, not a feature toggle
- **dnsblockd cluster / HA fabric** — `cluster_*` landed upstream (P2P, digest intervals). Would replace the current keepalived-VIP + two-independent-hosts model with a real consistency contract. Only worth it if the second host ever serves anything but failover
- **DNS-over-QUIC + DoH3** — `dns_doq_enabled` / `dns_doh3_*` exist upstream, off by default. Blocked behind a client-inventory question (which household devices would even use it) and the note above about the old DoQ overlay being rejected for build cost
- **Retention policy as an explicit dial** — the wrapper renders no `retention_*` keys, so 30d/90d/365d ride upstream defaults. Making them first-class options is a storage-budget decision (currently journal.db 4.6G + tracking.db 2.55G on the Samsung hot tier)

---

## Deferred / Rejected Ideas

| Idea                  | Status   | Reason                                                                                                |
| --------------------- | -------- | ----------------------------------------------------------------------------------------------------- |
| ZFS `datapool`        | Removed  | Forensically extracted + destroyed 2026-08-16; disks rebuilt as BTRFS RAID1 backup pool (`/mnt/pool`) |
| OpenZFS on macOS      | Rejected | Kernel panics (ADR-003)                                                                               |
| otel-tui on Darwin    | Rejected | 40+ min builds, disk exhaustion                                                                       |
| ComfyUI               | Removed  | Prefer using AI models via code directly                                                              |
| Authelia              | Removed  | Replaced by Pocket ID (passkey-based, simpler)                                                        |
| Prometheus            | Removed  | Replaced by SigNoz (full-stack observability)                                                         |
| Hyprland              | Removed  | Replaced by Niri (scrollable tiling). grimblast dependency purged (~122 MiB)                          |
| swww wallpaper daemon | Removed  | Ghost service crash-looping 1220+ times/boot. DMS manages wallpapers natively via IPC                 |
| DNS-over-QUIC overlay | Disabled | Breaks binary cache (40+ min builds)                                                                  |
| llama-cpp MFMA flag   | Removed  | No-op on RDNA 3.5 (Strix Halo). Only affects CDNA GPUs                                                |
| SearXNG rate limiter  | Removed  | Private LAN, no abuse vector. Redis removed too                                                       |
| `discard=none`        | Reverted | Would have bricked boot. `nodiscard` mount option confirmed working                                   |
| Git core.compression  | Removed  | Counterproductive for .nix files — poor compression, increases CPU. Level 9 removed                   |
