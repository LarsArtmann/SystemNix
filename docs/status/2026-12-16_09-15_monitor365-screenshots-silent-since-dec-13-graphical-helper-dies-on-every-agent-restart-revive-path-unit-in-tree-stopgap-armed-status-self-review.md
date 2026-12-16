# monitor365 screenshots were silent since Dec 13 00:20: the graphical helper dies on every agent restart and nothing revived it; revive path unit in tree, stopgap armed on the session, screenshots live again; status and self-review

## a. The answer

The last screenshots in the monitor.home.lan UI are from **2026-12-13 00:19:30 and 00:20:00** (the "00:19" the page shows). At **00:20:29 on 2026-12-13** a deploy restarted `monitor365.service` (systemd: `Stopping Monitor365 monitoring agent...`), and the stopping agent broadcast its IPC Shutdown to the graphical helper, which logged `Agent requested shutdown` and exited cleanly at 00:20:29. Screenshots and clipboard are collected by that helper (`monitor365-graphical-helper.service`, a user-manager unit inside the Wayland session); the agent-side screenshot collector is deliberately off. The helper is `wantedBy = graphical-session.target`, and that target only fires at a session start — the session has been up continuously since Dec 13 00:14:21, so nothing ever brought the helper back. Three days of no screenshots, no clipboard, and no error anywhere.

Second live proof during this session: a hand revival at 07:01:45 captured normally until 07:35:48; at **07:36:10 the health watchdog restarted the agent** ("server unhealthy (HTTP 000000) — restarting agent to clear circuit breaker"), the helper got the Shutdown broadcast again and died again. The agent restarts often (six restarts in three days: deploys plus watchdog flaps), so the helper dies at every one and only a logout would have revived it.

## b. What was done

1. **Revived the helper** at 07:01:45 (`systemctl --user start`): connected to the agent socket, captures every 30 s, server ingest 200s — until the 07:36 kill above.
2. **Root-cause fix in tree**, daemon commit `9c1e474a2` (verified: exactly one file, `modules/nixos/services/monitor365.nix`, my hunks only): a user path unit `monitor365-graphical-helper-revive.path` (`PathExists` on `/run/monitor365/agent.sock`, `Unit = monitor365-graphical-helper.service` — fires at arm when the socket exists and at every future agent restart) plus `Restart = on-failure` on the helper for crash recovery.
3. **Eval proof**: `nix eval` of the evo-x2 config (getFlake, full host config) renders `PathExists = /run/monitor365/agent.sock` and `Restart = on-failure`; parse-check and scoped `nix fmt --fail-on-change` clean.
4. **Stopgap while the fix waits for a deploy**: the same path unit hand-placed at `~/.config/systemd/user/monitor365-graphical-helper-revive.path`, enabled 08:59. Proven in the same step: the helper was dead at that moment and the path unit's arm fired immediately on the existing socket and started it. It stays armed, so the NEXT agent restart self-heals even without a deploy.
5. **Verified flowing again**: helper captures at 09:00:14 and 09:00:40 (3840x2160), server `POST /api/v1/events/upload/binary status=200` at 08:59 and 09:00.

## c. Evidence chain (all read live, unprivileged)

- Helper unit: active `Sun 2026-12-13 00:14:21` → inactive `Sun 2026-12-13 00:20:29`, `Result=success`, clean shutdown lines in the user journal; second instance 07:01:44 → dead 07:36:11.
- Agent stop lines: `systemd[1]: Stopping Monitor365 monitoring agent...` at 2026-12-13 00:20:29 and 2026-12-16 07:36:10; restart history shows six Stopped/Started pairs Dec 15–16 (02:34, 03:03, 11:19, 23:09, 03:11, 07:36).
- Watchdog: `monitor365-agent-watchdog.timer` every 5 min; 07:36:10 verdict "server unhealthy (HTTP 000000) — restarting agent to clear circuit breaker".
- Upstream source read (`crates/cli/src/daemon.rs`, `crates/graphical-helper/src/main.rs`): the agent broadcasts `HelperCommand::Shutdown` on its own shutdown; no relaunch mechanism exists upstream; the SystemNix module's `wantedBy` was the only starter.

## d. Harvest

- `docs/todo/services.md`: the 2026-11-21 row "graphical collectors have NEVER produced an event" was REWRITTEN — its premise is disproven for screenshots + clipboard (they work via the helper); the row narrows to the still-unproven agent-side collectors (notifications, afk_status, app_usage) and the X11-only `window_focused` xdotool failures on niri.
- `docs/todo/services.md`: NEW `[blocked:deploy]` row for the revive path unit deploy, with the post-deploy steps (verify one agent restart is survived, then delete the stopgap file and daemon-reload).
- `docs/todo/monitoring.md` + `TODO_LIST.md`: NEW `[ready]` row — screenshot freshness is unmonitored (a 3-day outage produced no signal); builds on the existing monitor365-server stats-endpoint row.
- Runbook `docs/services/monitor365.md`: new section "Graphical helper dies on every agent restart (2026-12-16)" with probes and the stopgap-cleanup step.

## e. Self-review

1. **The fix went into the shared tree before its eval ran** (deploy logs at 08:25–08:28 meant other sessions build from the tree of the moment; a parse-clean file is not an eval-clean file). The eval was run minutes later and is green, and the deploys of that window were gate-refusals — but the ordering was luck, not discipline; parse-check and eval belong in the same batch for a file under the auto-discovery tree.
2. **The stopgap shadows the deployed unit by name** once the deploy lands (user config wins over /etc in the unit search path). Content is identical, so behavior is right either way, but the file must be deleted after the deploy — the post-deploy step is in the library row, and a stale shadow file is exactly the class that outlives its reason.
3. **The daemon commit is footless** (`chore: auto-commit`, `9c1e474a2`). HEAD had moved before I could amend, and a history rewrite on a shared tree with 15-file batched commits is not worth the message; the hash is cited everywhere instead.
4. **The 07:01 revival was knowingly temporary**: the agent restarts every few hours, so it bought 35 minutes. Still the right move — it proved the diagnosis live (second death at the watchdog restart) and restored collection hours before the stopgap existed.
5. **No Gatus check covered the gap and none covers it yet** — the freshness row is queued, not built; until a deploy and that row land, a silent helper remains invisible to monitoring.
6. **Window_focused noise (unrelated, observed in passing)**: the agent-side collector fails on xdotool (X11-only) ~390 times consecutively on this Wayland desktop — recorded in the rewritten library row, not fixed here.

## f. Appendix (09:40, not a rewrite)

The stopgap earned its keep while this report was being written: at 09:26:11 the watchdog restarted `monitor365.service` again; the helper logged `Agent requested shutdown` and was STARTED AGAIN by the armed path unit in the same second (`Started Monitor365 Graphical Helper` at 09:26:11, new PID 1127564). Twelve captures followed in the next five minutes. The exact failure mode that caused the outage now self-heals in production, three days to the hour after it started.

Commit-state note: the doc pass (runbook, library rows, queue row, this report) was committed to the shared index but the hand commit was REFUSED by the pre-commit Nix-parse leg on ANOTHER session's staged `platforms/nixos/broadwell/*.nix` files (`undefined variable 'captures'`, in-flight sops work, not mine to unstage). The files stay staged and ride the auto-commit daemon's next batch; the status README entry shares that batch with a parallel session's entry.
