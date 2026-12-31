# Monitor365 "why is it all disabled": root causes found, six upstream fixes written (uncompiled), SystemNix changes not started — full status a to g

- **Report time:** 2026-12-31 18:31 CET (`date`)
- **Session:** agent session in SystemNix, started about 13:00 CET, interrupted once for length (resumed 15:25), paused by the owner about 16:05 to 18:28.
- **Request:** the owner pasted the Monitor365 device page of `evo-x2` and the Applications page: "Why is it all fucking disabled!?!?!?! READ, UNDERSTAND, RESEARCH, REFLECT. Break this down into multiple actionable steps … Keep going until everything works". Standing decision (runbook, 2026-11-28): every collector runs.
- **Tree at report time:** SystemNix HEAD `907f9fa92`, working tree clean for this session (nothing of mine in it). The index holds another session's staged report (`docs/status/2026-12-31_18-28_btop-on-the-lg-tv-…`), not mine.
- **Live state last read:** 15:25 CET (generation 1105, agent pid 1322243 started 15:22:57, server up since 12:33:24). Nothing was deployed, restarted or written by this session on the host.
- **Change footprint:** ZERO files changed in SystemNix. Six files changed in a private worktree of monitor365 (`~/.cache/m365-collectors/wt`, detached at `cb876b2d6`, the locked rev), uncommitted, not compiled.
- **Transcript before the checkpoint:** `.crush/compaction/cf6a25be-ed1b-4930-9bbb-de2f1460714c/1798726841-d11203cf6077.txt`

## Verdict in one paragraph

The page was right and wrong at once. Sixteen collectors really were off: they have no section in the embedded default TOML nor in the rendered one, so the agent never registered them — upstream's "all collectors ship enabled" decision of 2026-11-28 was never implemented for them. The two "Failed" rows are two real upstream bugs (the niri IPC request is not JSON; there is no capture camera on this host). The empty Applications page is a third (the in-session helper sends a payload shape the server cannot read, and the agent's own window collector is the broken one). Enabling the sixteen is a configuration change — but three of them need code fixes first, or they would be hollow or, for `sudo` and `ssh`, an event storm: their journal reader has no cursor and re-emits the whole journal every minute. Those fixes are written upstream-side but have not compiled once. The SystemNix half has not started.

## a) Fully done (research, all first-hand unless marked)

| # | Finding | How it was established |
| - | ------- | ----------------------- |
| 1 | The 16 "Skipped / disabled by config" collectors (arp, ndp, sudo, ssh, route, kmsg, kernel_module, memory_pressure, pcie_device, binary_integrity, usb_monitor, indoor_positioning, cell_tower, tcp_connections, login_session, package_history) are `None` in the agent's config: no section in `config.default.toml` and none in the rendered TOML (`644dblpv…-monitor365-config.toml` holds 17 sections), so `registry.rs` never registers them and `collector_runner.rs::report_unreported_config_collectors` records them as skipped | Source read at `cb876b2d6` + the rendered TOML of the running agent |
| 2 | Three of the sixteen cannot even be enabled from SystemNix at this pin: `nix/lib/settings.nix` declares no option for `tcp_connections`, `login_session`, `package_history` (the settings submodule refuses unknown keys) | `nix/lib/settings.nix` at `cb876b2d6`, option list |
| 3 | `window_focused` fails on niri because the collector writes the bare line `FocusedWindow\n`; niri deserializes its request as JSON and answers `{"Err":"error parsing request"}`; the JSON form `{"FocusedWindow":null}` answers the window | Live as uid 966 through the agent's own ACL grant (python over the socket, 14:4x); `window.rs` at the pin |
| 4 | The agent CAN reach the niri socket: `/run/user/1000` carries `group:monitor365-ipc:--x`, the socket is `srwxrwxr-x lars monitor365-ipc`, the agent is in that group and has `NIRI_SOCKET` set | `getfacl`, `ls`, `/proc/<pid>/environ` |
| 5 | The Applications page is empty because the server's app-usage view reads `$.app` and `$.title` (`crates/db/src/app_usage.rs:31-43`) while the graphical helper sends `{"app_name","window_title"}`; the agent's ActivityWatch bridge fails to deserialize the same payload every 30 s (`aw_integration.rs:72`), and the agent's own `window_focused` collector (the one with the right shape) is the broken one of finding 3 | Source + journal (187 consecutive failures by 13:19 UTC) |
| 6 | Camera: this host has no capture device. The only node is `/dev/video1`, "OBS Cam", `ID_V4L_CAPABILITIES=:video_output:` (the OBS virtual camera) | `udevadm info`, `/sys/class/video4linux/video1/name`, `lsusb` empty |
| 7 | The agent unit's `ProcSubset=pid` (upstream `nix/module.nix:367`) hides `/proc/net/*`, `/proc/modules`, `/proc/meminfo`: under it those paths read "No such file or directory"; with the default subset the same reads return 19 arp lines, 8,536 tcp and 112 tcp6 lines | Two transient-unit probes with the agent's sandbox properties as uid 966 (14:59) |
| 8 | Inference, not verified in source: the Hardware Info rows "CPU -", "0 physical / 0 logical", "Memory 0 GB" are very likely the same cause (system.info reads `/proc/cpuinfo` and `/proc/meminfo`); the serial is a root-only DMI file and needs an upstream change | Reasoned from finding 7 only |
| 9 | `sudo` and `ssh` need the journal: the `monitor365` user is in no journal group; with `SupplementaryGroups=systemd-journal` under the agent's sandbox `journalctl -t sudo` and `-t sshd --output=json` answer | Probe 2 |
| 10 | `kmsg` works: `/dev/kmsg` reads under `CAP_SYSLOG` in the agent's sandbox (`kernel.dmesg_restrict=1`) | Probe 1 and 2 |
| 11 | `route` can never produce on this host as pinned: the collector spawns `ip route monitor`, which iproute2 here refuses ("Command "monitor" is unknown"); `ip monitor route` runs | Probe 1 (refusal), probe 2 (runs) |
| 12 | `sudo`/`ssh` with journal access would be an event storm on the unpatched binary: `SudoMonitor::collect` and `SshMonitor::collect` pass the ELAPSED seconds as `since_epoch`, `JournalBackend::read` formats that as `DateTime::from_timestamp(60)` = 1970-01-01, so every poll runs `journalctl --since 1970-…`, reads the whole retained journal and returns every entry with no cursor; the agent's dedup window (5 s, 10,000 entries) cannot catch a 60 s poll | Source read (`sudo.rs:119-141`, `ssh.rs:80-99`, `journal.rs:48-80`, `middleware/mod.rs`). NOT observed live — the collector has never run with journal access here |
| 13 | Volumes per 24 h on this host: kernel lines 3,501; `sudo` lines 23,457; `sshd` lines 1,414; open TCP sockets 8,536 (+112 v6) | `journalctl` counts, `/proc/net/tcp` |
| 14 | Three collectors have no provider on this host: `mmcli -L` finds no ModemManager process (cell_tower); package_history reads dpkg and pacman logs only (NixOS has neither); indoor_positioning has no fingerprint map and emits nothing (source) | Probe 2 + source |
| 15 | `fs_event` has been hollow since 2026-11-28: `watch_paths = ["~/Documents"]` resolves against the agent's HOME (`/mnt/pool/services/monitor365`) and the journal says "Failed to watch "~/Documents": No path was found"; `/home/lars` is `drwx------+` with ACL mask `---`, so the agent cannot traverse into it | Journal, `getfacl`, probe 2 ("Permission denied") |
| 16 | A read-only bind of `/home/lars/Documents` into the agent's namespace works: the bound path lists the files, `findmnt` shows it `ro`, `inotify_add_watch` succeeds as uid 966 | Probe 2 (`BindReadOnlyPaths=`, 14:59) |
| 17 | Agent and server were healthy at 13:19 UTC: uploads answer 200 in 2.6 to 15.6 s, backlog 30, no stall; the agent had been restarted every 5 min from 11:32 to 12:37 by the agent watchdog during another session's server outage, healthy since 12:42 | Journal, `:9421/metrics` |
| 18 | `register_simple_collector!` ignores `interval_seconds` (arp, ndp, route, kmsg, kernel_module, memory_pressure, pcie_device, binary_integrity and others use the fixed `default_periodic()` cadence) | `crates/collectors/common/src/lib.rs:200` |
| 19 | Six upstream fixes written in the worktree (see b) | `git status` in the worktree |

## b) Partially done

**Upstream code, six files in `~/.cache/m365-collectors/wt` (monitor365 at `cb876b2d6`), uncommitted:**

| File | Change | Test added |
| ---- | ------ | ---------- |
| `crates/collectors/linux/src/window.rs` | The niri request is the JSON line `{"FocusedWindow":null}\n` (a named const, doc rewritten); the mock compositor records the request line | `niri_ipc_parses_focused_window_reply` now asserts the exact request bytes and that it parses as JSON |
| `crates/graphical-helper/src/main.rs` | The helper's `WindowFocused` payload is the domain `WindowEvent` (`app`, `title`, `pid`) instead of the ad-hoc object, and is sent only when the focused window changes | `window_event_is_the_domain_window_event`, `window_changes_only_on_a_new_app_or_title` |
| `crates/collectors/linux/src/route.rs` | Spawns `ip monitor route` (named const, doc), and WARNs with the exit status when the stream ends instead of sitting silently | `ip_accepts_the_monitor_command_line` (spawns the real `ip`, skips where absent) |
| `crates/collectors/auth-monitor/src/journal.rs` | `JournalBackend` keeps a cursor per identifier and `read_new()` returns only entries newer than it; `--since` is unix time (`@secs`); first read looks back one hour, an empty read keeps a 5 s overlap | Six tests on the pure helpers (`since_argument`, `first_since`, `next_cursor`) |
| `crates/collectors/auth-monitor/src/{sudo,ssh}.rs` | Both monitors call `read_new`; the file fallbacks get a real epoch instead of an elapsed value | existing tests |

- `cargo fmt --all -- --check` returns 0 on the worktree (after `rustfmt --edition 2021` on the six files).
- **NOT compiled, NOT tested, NOT linted.** Two verification runs failed for environment reasons before `cargo check` ran (see d): the correct target directory is under `/mnt/rust-cache/rust/` (the top level is root-owned). The next run is one command away.
- No patch files generated, no commit in monitor365, nothing pushed.
- The monitor365 checkout (`~/projects/monitor365`) has NINE unpushed commits on local master from another session (auto-commits of in-flight work: `collector_summary.rs`, `tile_cache.rs`, a DuckDB migration edit, `storage.rs`); `origin/master` is `c4735ada6`. The four files I touched are identical between `cb876b2d6` and that master.
- Sibling path dependencies of the workspace resolve in the worktree through ten symlinks I made in `~/.cache/m365-collectors/` (clipboard-monitor, collector-utils, hardware-identity, mic-monitor, monitor365-ui-sdk, printer-monitor, screenshot-monitor, ssh-key-monitor, storage-collector, wireguard-collector → `~/projects/<name>`).

**Design decided for SystemNix (nothing written):**

- `platforms/nixos/system/configuration.nix`, `services.monitor365.settings.collectors`: enable arp, ndp, kmsg, kernel_module, memory_pressure, pcie_device, binary_integrity (no interval: the binary ignores it), `usb_monitor` at 30 s; `camera.enabled = false` (no capture hardware), `notifications.enabled = false` and `scheduled_task.enabled = false` (no Linux implementation; removes the start-up warning); `fs_event.watch_paths` to the bound path.
- `modules/nixos/services/monitor365.nix`: `ProcSubset = "all"` (mkForce — upstream sets it plain), `monitor365` user into `systemd-journal`, a read-only bind of the owner's Documents into the agent's namespace, `sudo`/`ssh`/`route` enabled ONLY beside the patches they need (so the enablement cannot outlive the patch), and `tcp_connections` (60 s) + `login_session` through `MONITOR365__COLLECTORS__…` environment variables, because the pinned settings type has no option for them (prefix and separator read in `crates/config/src/lib.rs:152`).
- The package override: `pkgs.monitor365.overrideAttrs` with a guarded `postPatch` that applies each patch only while the buggy line is present, skips once the pin carries the fix, and fails loudly when neither form is found (a stale plain `patches` entry would break every build at the next lock wave). The dependency artifacts of the current pin are still in the store (`n44bcs555y…-monitor365-deps-0.1.0`, prepared source `akqxlfplvz…`), so only the workspace crates rebuild.
- One deploy carrying both halves, after the patched agent built in a clean worktree.

## c) Not started

1. Compiling, testing and linting the six upstream files (the unit `m365-collectors-verify` is the ready script: `~/.cache/m365-collectors/verify.sh`).
2. Patch files + the package override in SystemNix.
3. Every SystemNix edit (configuration.nix, monitor365.nix).
4. Evaluation, lint and build gates from a clean worktree.
5. Deploy and the per-collector live proof.
6. Runbook (`docs/services/monitor365.md`), TODO rows, CHANGELOG, upstream commit.
7. Harvesting this report's follow-ups into `TODO_LIST.md` and the domain library.

## d) Mistakes of this session

1. **Two hours of research before the first byte changed.** Thorough, and it found four bugs that would have bitten — but the config-only half (ten collectors, camera, notifications) could have been in the tree after the first hour.
2. **The verification script refused itself on a wrong reading.** My pressure check summed the `some` and `full` `avg10` fields of `/proc/pressure/io` into "2218" and refused a calm box (io PSI was 22 %). Fixed with `exit` after the first field.
3. **`CARGO_TARGET_DIR` on a root-owned directory.** `/mnt/rust-cache` is `root root`; five cargo commands failed with "Permission denied" at `target-m365-collectors…`. The writable place is `/mnt/rust-cache/rust/<name>`. Cost: one whole run.
4. **Formatted with the wrong edition first** (`rustfmt --edition 2024`; the workspace is 2021). Re-ran with 2021; `cargo fmt --check` is clean.
5. **Wrote a test against a guessed API** (`event.payload().ok().or(None)?`): the method returns `Result<T>`; rewritten panic-free as `Option<()>`.
6. **The session ran too long once** (interrupted for context), and after the resume I did not re-read the live agent state past 15:25.
7. **Leftovers on the host, none harmful, all named here:** `/run/m365-sandbox-probe.sh` (root 0755, tmpfs, gone at reboot); an empty root-owned `/mnt/pool/services/monitor365/watched-documents` made with `sudo mkdir -p` for the bind probe (inside the agent's storage directory); ten symlinks, two probe outputs and `verify.sh` under `~/.cache/m365-collectors/`; the worktree registered in monitor365's `git worktree list`. Two transient units (`m365-sandbox-probe`, `m365-sandbox-probe2`) ran as root for about 10 s each with the agent's sandbox properties and were collected.
8. **No `todos` list was kept** although the checkpoint asked for one.
9. A typed `ip -V` in the tool shell was blocked by Crush's guard (known rule: guarded binaries go through a script).

## e) What should improve

**Upstream (monitor365):**

- `config.default.toml` should carry the sixteen collectors, or the sentence "all collectors ship enabled" is false for them.
- `nix/lib/settings.nix` should declare `tcp_connections`, `login_session`, `package_history`.
- `register_simple_collector!` ignores the configured interval: either honour it or refuse it in validation. A field the binary ignores is a trap.
- `CollectorState.enabled` is `interval_seconds > 0`: event-driven collectors read as "disabled" in the config surface.
- A collector that cannot produce on a host (no modem, no package manager, no fingerprint map) should report that in its health instead of "running" over nothing.
- `screenshots` and `clipboard` on the agent should read "delegated to the graphical helper" when a helper is connected, not "disabled by config".
- The file fallbacks of the auth monitors (`auth.log`, `secure.log`) have a placeholder timestamp parser and no cursor either: the same storm on any host with those files.
- Hardware serial needs root (DMI): expose it to the agent through a credential or a `system.info` source of its own.
- The server logs three WARN lines per upload for "update is a no-op (unchanged)" — noise that hides real failures.
- `cloud_sync_consecutive_failures` stays at its last value after success (6 while healthy).
- The Applications page hint should name the runtime failure of `window_focused`, not tell the reader to enable a collector that is enabled.

**SystemNix:**

- The `drain_filter` of 2026-10-27 is still armed ("DISARM after the drain (T09 window)") — not this session's, still there.
- The runbook's item 5 ("All collectors ON again") was marked done on 2026-11-28 while sixteen collectors were not; a claim about a device page should be proven from the device page.
- The root disk was 98 % full (16 G free) at 15:07 — not mine, noticed in passing.

## f) Next, in order

1. Run `~/.cache/m365-collectors/verify.sh` with `CARGO_TARGET_DIR=/mnt/rust-cache/rust/m365-collectors`; read `check`, `test` and `clippy` results; fix what they name.
2. Generate the patches: `git diff` in the worktree → `pkgs/monitor365-patches/*.patch` in SystemNix (four files' worth: niri request, helper payload, route command, journal cursor).
3. Write the guarded `postPatch` override on `pkgs.monitor365` and on the helper package in `modules/nixos/services/monitor365.nix`; track the patch files in the same batch as the reference.
4. In the module: `ProcSubset = lib.mkForce "all"`, with the probe evidence in the comment.
5. In the module: `users.users.monitor365.extraGroups = [ "systemd-journal" ]`, beside the `sudo`/`ssh` enablement that needs it.
6. In the module: enable `sudo`, `ssh`, `route` in `services.monitor365.settings.collectors`, in the same `mkIf` block as the patch override.
7. In the module: `tcp_connections` (60 s) and `login_session` through `MONITOR365__COLLECTORS__…` environment variables; prove the names with `monitor365 check` against the rendered TOML.
8. In the module: the read-only bind of the owner's Documents and the mount point that exists before the unit starts (tmpfiles `d` line; probe whether systemd 262 creates a missing bind destination on a switch).
9. In `configuration.nix`: enable arp, ndp, kmsg, kernel_module, memory_pressure, pcie_device, binary_integrity, `usb_monitor` (30 s); `fs_event.watch_paths` to the bound path.
10. In `configuration.nix`: `camera.enabled = false`, `notifications.enabled = false`, `scheduled_task.enabled = false`, each with its reason.
11. Keep `package_history`, `cell_tower`, `indoor_positioning` off with a comment that names the missing provider (pending question 2).
12. Evaluate `services.monitor365.settings.collectors` and the rendered TOML; confirm the three env keys and every section.
13. Build the patched agent and helper packages alone, in a detached worktree, with `--no-link --print-out-paths`.
14. Run the repo's gates from that worktree (`nix flake check --no-build`, the lint checks, the systemd shape audits).
15. Deploy: holder check, pressure gates, then `nix run .#deploy`; wait for `deploy exited code=` before reading the log.
16. Prove each newly enabled collector live: journal lines at start, `collector_cycles` on `:9421/metrics`, events on the device page — one by one, named.
17. Prove the two dangerous ones by their numbers: `sudo` and `ssh` event counts per hour against the journal's line counts (a cursor that fails shows as a flood within minutes — watch the first three polls).
18. Prove `window_focused`: no `xdotool` error in the journal, `WindowFocused` events with `app` and `title`, rows on the Applications page.
19. Prove the helper: no "Failed to deserialize WindowEvent payload" line after its restart.
20. Prove `fs_event`: a file created under Documents appears as an event.
21. Prove `route`: `ip monitor route` alive, a route event on the next failover flap.
22. Prove Hardware Info shows CPU, cores and memory again (finding 8) — or record that it does not.
23. Read the first hour's event volume of `tcp_connections` and `kmsg`; adjust the cadence if the DB grows visibly.
24. Update `docs/services/monitor365.md`: extend item 5 with the sixteen, the three that have no provider, the sandbox grants, the patches and their lift conditions.
25. Add the `docs/todo/upstream.md` rows of section e.
26. Commit the six upstream files in monitor365 (a proper message, through its hooks), without pushing (question 1).
27. A `CHANGELOG.md` entry.
28. Remove `/run/m365-sandbox-probe.sh`; let the planned tmpfiles rule own `watched-documents`, or remove the directory if the design changes.
29. After the owner pushes monitor365: float the lock, confirm each guarded patch skips, and delete the patches and their lift notes.
30. Add `config.default.toml` entries and the three missing `settings.nix` options upstream once question 1 is answered.
31. Queue the honest-status feature upstream (a collector reports "no provider on this host").
32. Queue the "delegated to the graphical helper" health text upstream.
33. Re-rank this report's follow-ups into `TODO_LIST.md` and `docs/todo/services.md` (at most three new rows) once the owner answers.

## g) Questions I cannot answer myself

1. **Pushing monitor365.** Local master there carries nine unpushed auto-commits of another session (in-flight server and migration work). I will not push them. Should my upstream fixes sit as commits on that local master plus guarded downstream patches in SystemNix until somebody pushes — or do you push master now so the lock can float today?
2. **The three collectors without a provider on this host** (`package_history`: no dpkg or pacman; `cell_tower`: no modem; `indoor_positioning`: no fingerprint map). Off with a documented reason (honest "disabled by config", my recommendation), or on (green on the page, hollow underneath)?
3. **Volume acceptance.** With `sudo` and `ssh` on, this host would add up to about 25,000 events a day (one per journal line — the sudo journal alone holds 23,457 lines in 24 h), `kmsg` about 3,500, `tcp_connections` one batch a minute over about 8,500 sockets. Is that the data you want at that rate, or should `sudo` be sampled or filtered?

## Not harvested on purpose

The rows of section f are **deliberately not harvested** into `TODO_LIST.md` or `docs/todo/*.md` yet: the owner asked for this report and then a wait. Questions 1 to 3 change rows 1, 11, 26 and 30. Nothing in the tree changed in this session; the worktree and the cache directory above hold every byte of it.
