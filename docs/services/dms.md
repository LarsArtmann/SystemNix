# dms (DankMaterialShell) — desktop shell runbook

**Service:** user unit `dms.service` (upstream HM module `dankMaterialShell.homeModules.dank-material-shell`, wrapped by `programs.systemnix-quickshell` in `platforms/nixos/desktop/quickshell.nix`, enabled at `platforms/nixos/users/home.nix:197`). Input: `github:AvengeMedia/DankMaterialShell` (floats on `?ref=master` — bump-verify per the flake comment: `nix build .#dms-shell`, then a fresh-session HM check). DMS is Quickshell-based and replaces Waybar, Dunst, wlogout, rofi, and (from 2026-10-04 to 2026-12-16) the standalone polkit agent, which owns the slot again since 2026-12-16 (next section). It starts with the compositor (`wayland.systemd.target` = `niri.service`) — no graphical session, no dms. Deep agent reference: [docs/agents/desktop.md](../agents/desktop.md).

## Polkit: the agent of this desktop, and a verdict that never worked

- **State (2026-12-17): polkit-gnome is the agent, and DMS registers none.** `DMS_DISABLE_POLKIT=1` is set on the dms unit (`platforms/nixos/desktop/quickshell.nix`) and home-manager's `polkit-gnome` runs as `polkit-gnome.service` (`platforms/nixos/users/home.nix`). polkit-gnome is registered: `pkcheck --action-id org.freedesktop.hostname1.set-hostname --process <pid of niri> --allow-user-interaction` WAITS on it, where the same request for a session without an agent answers `Authorization requires authentication but no agent is available.` at once (measured 2026-12-17 00:12 to 00:16, four runs).
- **The swap rested on a wrong premise (corrected 2026-12-17).** It was ordered by a "slot UNOWNED" verdict that looked for an owner of the session-bus name `org.freedesktop.PolicyKit1.AuthenticationAgent`. No agent built on libpolkit-agent ever owns that name: the library registers the agent's listener object on the agent's SYSTEM bus connection and takes no session-bus name (polkit 127, `src/polkitagent/polkitagentlistener.c:220` and `:327`). That verdict had never passed: 19 FAIL, 3 SKIP and 0 PASS in the retained deploy logs of 2026-11-23 to 2026-12-16. DMS's own agent registered all along: four days of dms journal carry `[PolkitService] Initialized successfully` and not one `failed to register listener` line (quickshell logs that warning when `polkit_agent_listener_register` fails). The 2026-12-14 measurements (a restart left the name unowned; quickshell's SESSION-bus connection carried no object at the agent path) read the session bus, where this library keeps nothing, so they proved nothing. A "real request answered no agent" run from an agent shell names the shell's own session, which has no agent by design.
- **History (2026-10-04):** DMS's compiled agent (`Quickshell.Services.Polkit` inside quickshell, dialog rendered by DMS's themed `Modals/PolkitAuth*.qml`) replaced niri-flake's `niri-flake-polkit.service` (`polkit-kde-agent-1`), whose QQC2 dialog aborted on every request (`module "fusion" is not installed`, 191 crash-loop restarts) and which raced DMS for the registration (`An authentication agent already exists for the given subject`, 2026-10-04 05:11). The KDE unit stays disabled in `modules/nixos/desktop/niri-config.nix`.
- **Registration does not retry:** DMS's `PolkitService` registers once at startup; a failed registration (the subject already has an agent) is one WARN and the shell stays up without an agent until it restarts.
- **The verdict (2026-12-17): one implementation for every probe.** `scripts/lib/polkit-agent.sh` reads the agent unit this host declares. `/etc/systemnix/polkit-agent-unit` names `polkit-gnome.service` on line 1 and may name a journal signature of a failed registration on line 2. polkit-gnome reaches its main loop only after `polkit_agent_listener_register` succeeds and exits otherwise, so an active unit is a registered agent. The `polkit-agent-metrics` collector, deploy.sh's `polkit_agent_heal` and the post-deploy battery's desktop leg share it (fixture legs: `scripts/test-polkit-agent.sh`, Leg G of `scripts/test-post-deploy-probe-fixtures.sh`). Another connection cannot ask D-Bus for the object (a GDBus connection answers `Sender is not authorized to send message`), and polkitd has no call that lists agents.
- **How to read the state (agent-safe):**

  ```bash
  systemctl --user is-active graphical-session.target polkit-gnome.service
  cat /var/lib/prometheus-node-exporter/textfile_collectors/polkit.prom
  ```

  The end-to-end proof is the pkcheck A/B of the first bullet. Its dialog needs an output: `niri msg outputs` must list one (at night the display is off, and polkit-gnome then logs `gdk_monitor_get_workarea: assertion 'GDK_IS_MONITOR (monitor)' failed`).
- **To give the desktop back to DMS's themed prompt (the owner's choice):** remove `DMS_DISABLE_POLKIT` here, disable `services.polkit-gnome` in `users/home.nix`, write `dms.service` and `failed to register listener` as the two lines of the contract file in `modules/nixos/desktop/niri-config.nix`, deploy, and prove it with the pkcheck A/B.
- **Opt-out env:** `DMS_DISABLE_POLKIT=1` disables DMS's agent. From 2026-10-04 to 2026-12-16 this runbook said NEVER set it (the slot would be unowned with no fallback agent); since 2026-12-16 it is SET on the dms unit, because polkit-gnome is the agent (first bullet). The KDE-agent defect is queued upstream (`docs/todo/upstream.md`, verify-before-filing gate applies).

## Env + unit hardening (quickshell.nix Service overrides)

| Knob                  | Value                    | Why                                                                                                                                                                                                              |
| --------------------- | ------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `DMS_DISABLE_MATUGEN` | `1`                      | matugen package removed (`enableDynamicTheming = false`); DMS still probes `which matugen` and warns — the env skips the probe (Theme.qml).                                                                      |
| `DMS_DISABLE_POLKIT`  | `1` (since 2026-12-16)   | See above: polkit-gnome is the agent; the owner's choice is open.                                                                                                                                                |
| `MemoryMax`           | `4G`                     | Defense-in-depth after the 2026-06-30 rofi OOM (7 GB leak → compositor killed); DMS is now launcher, clipboard, and all modals. One real polkit prompt also exercises this cap.                                  |
| `Restart`             | `always`, `RestartSec 2` | Upstream Quickshell ScriptModel UAF (issue #863) fires on rapid toplevel churn (polkit dialogs, window storms) — crashes are expected, recovery must be fast, backoff prevents the 2026-07-11 288-restart storm. |
| `StartLimitBurst`     | `30` / 5 min             | Losing the shell is worse than quick restarts; clear with `systemctl --user reset-failed dms`.                                                                                                                   |

## Lock-screen authentication (declarative PAM)

**Policy (2026-12-21).** DMS resolves lock-screen PAM at runtime (`Modules/Lock/Pam.qml`). This host keeps that policy in NixOS-rendered PAM files, never in a runtime `dms auth sync`:

- `modules/nixos/desktop/dms-lock-pam.nix` (enabled in `platforms/nixos/system/configuration.nix` as `services.dms-lock-pam.enable = true`) renders two services:
  - `/etc/pam.d/dankshell` — password-only, minimal (`pam_unix` sufficient + `pam_deny`, account `pam_unix`, password `pam_deny`, session `pam_permit`); no `pam_u2f`/`pam_fprintd`, no gnome-keyring, no `pam_systemd`/`loginuid` side effects.
  - `/etc/pam.d/dankshell-u2f` — key-only (`pam_u2f` with `cue nouserok timeout=10`); DMS owns OR/AND policy above it, and a custom security-key service must stay key-only.
- `platforms/nixos/desktop/quickshell.nix` sets `lockPamPath = ""` (Auto), `lockPamExternallyManaged = false`, `lockPamInlineFprint = false`, `lockPamInlineU2f = false`, `lockU2fPamPath = ""`, `enableFprint = false`, `enableU2f = false`, `u2fMode = "or"`. A Home Manager assertion fails eval unless the NixOS module and both services exist; `checks.dms-lock-pam-guards` pins the rendered files, settings and `pamu2fcfg` on PATH.
- DMS's Auto source prefers the installed `/etc/pam.d/dankshell` over the per-user `~/.local/state/dms/pam/dankshell` fallback from `dms auth resolve-lock`, and `/etc/pam.d/dankshell-u2f` over its bundled key-only asset. No `dms auth sync` (which may ask for sudo in a terminal) is involved.
- **evo-x2 has no fingerprint reader** (USB probe 2026-12-21), so `enableFprint` stays false and fprintd is not installed. If a reader arrives: enable `services.fprintd.enable = true`, enroll with `fprintd-enroll`, then set `enableFprint = true` and deploy; DMS does not enroll.

**Enroll a security key (U2F).** `pamu2fcfg` comes from `pkgs.pam_u2f` in `home.packages` (`platforms/nixos/users/home.nix`):

```bash
mkdir -p ~/.config/Yubico
pamu2fcfg > ~/.config/Yubico/u2f_keys   # touch the key when prompted
dms auth validate --purpose u2f --path /etc/pam.d/dankshell-u2f
```

Then set `enableU2f = true` in `platforms/nixos/desktop/quickshell.nix` (keep `u2fMode = "or"` for standalone unlock; `"and"` requires the key after password/fingerprint), deploy, and test the lock screen with a terminal open. `enableU2f = true` with no mapping fails the key check; never point the security-key source at `/etc/pam.d/login`.

**System PAM escape hatch.** `lockPamExternallyManaged = true` hands the whole factor policy and ordering to the NixOS-rendered `/etc/pam.d/login` stack, and suppresses DMS's separate fingerprint/U2F prompts when that stack already includes them. Prefer the declarative `dankshell` service unless an administrator-owned stack (authselect, LDAP, Kerberos, systemd-homed) owns the policy.

**Inspect and validate:**

```bash
dms auth list-services --json     # dankshell and dankshell-u2f must be listed
dms auth validate --service dankshell
dms auth validate --purpose u2f --path /etc/pam.d/dankshell-u2f
cat /etc/pam.d/dankshell
```

Upstream reference: https://duxlabs.dev/docs/2.3/dms/lock-screen-authentication (the pinned DMS 2.2-beta already carries the `dms auth` CLI, bundled PAM assets and settings keys).

## Settings split-brain (HM symlink vs DMS runtime file)

- `plugin_settings.json` is the HM-managed symlink (declarative). `settings.json` STARTED as an HM symlink but DMS replaces it with a real file at runtime (expands 19 declarative keys to 530+ with defaults + UI changes); since 2026-09-29 it is a DMS-owned runtime file — DMS watches it and hot-reloads external edits (jq + atomic mv is a supported mutation path; a parse error makes DMS keep its in-memory copy and log, never clobber). UI edits to either file are ephemeral across rebuilds — only Nix-declared settings survive.
- `scripts/deploy.sh` backs up real-file versions of both (`settings.json` + `plugin_settings.json` → `<name>.pre-deploy.<timestamp>.bak`) before `nh os switch` overwrites them with symlinks. Restores are manual: diff the newest `.pre-deploy.*.bak`, re-apply wanted keys into the Nix declarations (durable) or the runtime file (ephemeral).
- **Plugin id == nix key:** a plugin's `plugin.json` `id` MUST equal the `plugins.<attr>` key or the `enabled: true` written to `plugin_settings.json` misses `getPluginSetting(manifest.id, "enabled")` — all embedded systemnix plugins follow id == key == dir name. Community plugins showing `[disabled]` in `dms ipc call plugins list` still work: launcher instances are created on trigger-demand, bypassing the enabled gate.
- **A running DMS does not see new plugin dirs or settings changes from a deploy** — `dms ipc call plugins reload <id>` re-reads QML for EXISTING plugins only, not first-time discovery or startup-loaded settings; restart the unit (`pkill bin/dms` — `Restart=always` supervises — or `systemctl --user restart dms` when available).

## Ops quick reference

- **Restart:** `systemctl --user restart dms` (owner/interactive shell; agent shells are NNP-sandboxed — ask the owner or use an owner-launched session).
- **Notifications:** DND semantics, per-app mute rules, `dms ipc call notifications enableDoNotDisturbFor <minutes>`, `dms notify` — full matrix in [docs/agents/desktop.md](../agents/desktop.md) (2026-09-29 storm aftermath; `notificationDndAllowCritical: false` lives in the runtime settings.json).
- **Desktop-death monitoring:** `niri-health-metrics` textfile collector + Gatus "Niri Compositor" freshness composite own the liveness paging (desktop died / crash loop); DMS itself has no dedicated check. Agent registration has its own: the `polkit-agent-metrics` textfile and the Gatus check "Polkit Agent Slot" (since 2026-10-04; its verdict is `scripts/lib/polkit-agent.sh` since 2026-12-17, see the polkit section).
- **Open verification (owner at machine):** one real polkit prompt must render under the 4G cap, zero `is not installed` aborts (verified zero in the retained journal window 2026-11-15→23; window pre-dates the disable's deploy, so the 24h leg needs the next graphical-login cycle to complete). With polkit-gnome as the agent since 2026-12-16 the prompt is its GTK dialog until the owner returns the desktop to DMS. → `docs/todo/desktop.md` blocked:user row.

## Related

- [docs/agents/desktop.md](../agents/desktop.md) — full desktop reference (DMS/Quickshell/niri/session manager, plugin split-brain detail)
- [docs/services/forgejo.md](./forgejo.md)-style runbook conventions; the polkit race narrative: `docs/status/2026-10-04_10-53_polkit-agent-registration-race-fix-and-daemon-amend-damage-report.md`
