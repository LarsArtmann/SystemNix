# display-manager (SDDM) — login, greeter and stale-session runbook

**Service:** `display-manager.service` (SDDM 0.21.0 on evo-x2), the greeter on `seat0`/`tty1`. The desktop itself is a separate user-manager stack: `graphical-session.target`, `niri.service`, `dms.service` and their followers live under `user@1000.service`, not under SDDM. This split is why restarting the display manager alone does not clear a stale desktop session.

## What the display manager owns, and what it does not

- **SDDM owns:** the greeter process and its X server, the greeter's logind session, display-server startup, PAM login, and the handoff that creates a new user session.
- **The user manager owns:** `niri.service`, `dms.service`, `niri-session-manager.service`, `swayidle.service`, `helium.service` and the other graphical units, plus the sticky environment block (`XDG_SESSION_ID`, `XDG_VTNR`, `DISPLAY`, `WAYLAND_DISPLAY`).
- **A login is rejected when a stale compositor is still active.** `/run/current-system/sw/bin/niri-session` starts with `systemctl --user -q is-active niri.service`; if that succeeds it prints `A niri session is already running` and exits 1. SDDM then reports `Auth: sddm-helper exited with 1` / `HelperExitStatus(9)`, and the greeter stays up.
- **A stale headless niri is not "no session".** `loginctl` can show no seat session for the user while `niri.service` is still active in the user manager with a dead `XDG_SESSION_ID`. That is exactly the state that blocks every login.

## The two healing hooks

`modules/nixos/desktop/display-manager-heal.nix` renders `scripts/display-manager-heal.sh` as `display-manager-heal` and wires it twice:

1. **`display-manager.service` `ExecStartPre`** runs `display-manager-heal --reap-greeters --user lars --unit niri.service …` on every restart. This is the only path that may reap a stuck greeter, because a reap can make SDDM cycle its display.
2. **SDDM PAM auth** runs the same healer with `stdout` before the module path and `optional` control, so a login attempt can clear stale user units before the new session is created. `optional` means a healer failure never blocks the login.

The healer:

- skips a user with a live logind graphical session;
- checks and stops only the configured session units (`services.display-manager-heal.sessionUnits`);
- uses `systemctl --user --machine=<user>@.host` because the PAM/pre-start context is root, and root cannot reach `/run/user/<uid>` with `XDG_RUNTIME_DIR=... systemctl --user` (`Operation not permitted`);
- reports a WARN when that user bus cannot be reached, instead of reading the failed probe as "inactive";
- unsets the sticky session environment, stops `graphical-session.target` before the stale units, resets failed units, and removes stale `wayland-*`, `niri.wayland-*.sock` and `dms-migrate-*.lock` files under `/run/user/<uid>`;
- never exits non-zero for a heal failure (exit 0 except bad arguments), and broadcasts a heal/warn summary with `wall`.

## Diagnosis

Read the user manager, not only SDDM:

```bash
systemctl --user --machine=lars@.host is-active niri.service
systemctl --user --machine=lars@.host show-environment | grep -E '^(XDG_SESSION_ID|XDG_VTNR|DISPLAY|WAYLAND_DISPLAY)='
loginctl list-sessions --no-legend | awk '$4 == "seat0" || $6 == "greeter"'
loginctl show-session <id> -p State -p Active -p Class
journalctl -u display-manager --since "-15min" --no-pager
```

The failure signature is `niri.service` active while no user session holds `seat0`, or a session id in the user-manager environment that `loginctl show-session` does not know. SDDM's journal shows the bounce as `Session started true` followed by `Auth: sddm-helper exited with 1` and `HelperExitStatus(9)`.

## Recovery ladder

Do these in order, as the primary user unless a step says root:

1. **Check for a live desktop first.** If `loginctl` shows an active user session on `seat0`, do not stop `graphical-session.target` or the compositor; that would log the owner out.
2. **If there is no live graphical session but `niri.service` is active**, clear the stale user state:
   ```bash
   systemctl --user unset-environment XDG_SESSION_ID XDG_VTNR WAYLAND_DISPLAY DISPLAY XDG_SESSION_TYPE XDG_CURRENT_DESKTOP NIRI_SOCKET
   systemctl --user stop graphical-session.target
   systemctl --user stop niri.service dms.service niri-session-manager.service swayidle.service helium.service
   systemctl --user reset-failed
   ```
   The target stop can be canceled by a live trigger path (for example `monitor365-graphical-helper-revive.path`); stop that trigger first or retry the target stop, then verify with `systemctl --user is-active graphical-session.target`.
3. **Remove stale runtime files** under `/run/user/1000` only after the compositor is gone: `wayland-*`, `niri.wayland-*.sock`, `dms-migrate-*.lock`.
4. **Restart the display manager only when no live graphical session exists:**
   ```bash
   sudo systemctl restart display-manager.service
   ```
   Its `ExecStartPre` runs the healer with `--reap-greeters`, which also clears a `closing` greeter that still holds `tty1`/DRM.
5. **Verify the next login:** exactly one active user session on `seat0`, `niri.service` and `dms.service` active, a `display-manager-heal` journal line (not `exit code 2`), and no stale `closing` greeter session.

## Traps

- **Never kill a greeter out from under a running desktop.** A direct greeter kill makes SDDM recreate its display; the new X server can take DRM master and the live niri loses page flips (`Page flip commit failed ... Permission denied`), which can end the user's session. Use `systemctl restart display-manager` only when no live graphical session exists.
- **`systemctl stop`'s exit code is not state.** A waiting `Wants=` can restart a unit about two seconds after a successful stop. Verify with `systemctl --user is-active` or `pgrep -cf '[n]iri --session'`.
- **A failed user-bus probe is not "inactive".** As root, `XDG_RUNTIME_DIR=/run/user/<uid> systemctl --user` fails; use `systemctl --user --machine=<user>@.host`. The healer now warns when the bus is unreachable.
- **A `/run/systemd/system/...` drop-in is temporary.** It survives `daemon-reload` and service restarts, but `/run` is tmpfs: it disappears at reboot. A durable fix must land through a deploy so `/etc/systemd/system` and `/etc/pam.d/sddm` point at the rebuilt healer.
- **`loginctl show-session` prints properties in its own order.** Query one property per call when the answer decides an action; a multi-property call can read `Class` before `State`.
- **A `closing` greeter is a known SDDM state.** `Class=greeter Active=no State=closing` means the greeter was stopped but its scope/X server has not exited; it can hold `tty1` and a DRM master. The `--reap-greeters` pre-start path is the sanctioned repair, and only when no live desktop is using the seat.

## Related

- `docs/agents/desktop.md` — "Display-manager session teardown" and the user-manager drop-in rule.
- `scripts/display-manager-heal.sh` — the healer.
- `modules/nixos/desktop/display-manager-heal.nix` — module, hooks and the PAM-order assertion.
- `scripts/test-display-manager-heal.sh` — the stubbed-`PATH` fixture (live session, stale units, stop order, env scrub, socket cleanup, unreachable bus, closing greeter, survivor). Run it with `bash scripts/test-display-manager-heal.sh`; the flake check is `checks.x86_64-linux.display-manager-heal-selftest`. `HEAL_RUNTIME_ROOT` is a test-only override of `/run/user`.
- `docs/status/2026-12-17_21-30_stale-headless-niri-bounced-logins-display-manager-restart-blind-fixed-live-healer-fixed-in-tree-dropin-durable-deploy-blocked-full-status-self-review.md` — the 2026-12-17 incident and live recovery.
