# No desktop after the 2026-12-12 reboot: a full `user@1000.service` shadowed the user-manager template

> Status: root-caused, live-repaired (runtime drop-in), fixed in tree, **deploy pending**. In tree: `modules/nixos/desktop/audio.nix` (`overrideStrategy = "asDropin"`), `modules/nixos/services/systemd-shape-audit.nix` (host-side class 11), `docs/agents/desktop.md`, `AGENTS.md`, `docs/todo/desktop.md`.

## What the owner saw

A planned reboot at 22:02 (after `pre-reboot-check` passed 21/4/0) came up **without a desktop**. No login prompt that leads anywhere: SDDM's greeter appeared, a login attempt produced a black screen, and `loginctl list-sessions` held only the two linger managers (`hermes`, `monitor365`) — no `lars` session. There was no error on screen.

## Root cause

`modules/nixos/desktop/audio.nix` gave the user manager the PipeWire RT rlimits (the 2026-12-02 audio fix) with

```nix
systemd.services."user@${toString uid}" = { after = …; wants = …; serviceConfig = { LimitRTPRIO = 95; … }; };
```

`user@1000` is an INSTANCE of the `user@.service` template. Without `overrideStrategy = "asDropin"`, NixOS renders a **full** `/etc/systemd/system/user@1000.service` — which shadows the package's template and therefore has **no `ExecStart`**. The chain, straight from the journal:

1. `systemd[1]: user@1000.service: Cannot add dependency job, ignoring: Unit user@1000.service has a bad unit file setting.` (964 lines in the previous boot too)
2. `systemd-analyze verify /etc/systemd/system/user@1000.service` → `user@1000.service: Service has no ExecStart=, ExecStop=, or SuccessAction=. Refusing.`
3. `systemd-logind: Failed to start user service 'user@1000.service'` → no user manager for uid 1000
4. `pam_systemd(login:session): Varlink call io.systemd.Login.CreateSession failed: io.systemd.System` → the session itself is refused
5. `sddm[4431]: Auth: sddm-helper exited with 1` … `Error from greeter session: "Process crashed"` → SDDM loses its greeter and never returns to a usable login

The desktop did not "break": on every boot of generation 1044 (created 2026-12-11 21:00) it could never start. The settings themselves were added 2026-12-02/04; nothing had deployed since, so the defect waited for the first boot of the generation that carried it.

## Live repair (no deploy, ~5 minutes)

A runtime drop-in restores the template's `[Service]` essentials on the instance:

`/run/systemd/system/user@1000.service.d/50-repair.conf` — `User=%i`, `PAMName=systemd-user`, `Type=notify-reload`, `ExecStart=… /lib/systemd/systemd --user`, `Slice=user-%i.slice`, `ReloadSignal=RTMIN+25`, `KillMode=mixed`, `Delegate=pids memory cpu`, `DelegateSubgroup=init.scope`, `TasksMax=infinity`, `TimeoutStopSec=120s`, `KeyringMode=inherit`, `OOMScoreAdjust=100`, the three `*PressureWatch=skip`. Then `systemctl daemon-reload && systemctl restart user@1000.service && systemctl restart display-manager.service`.

Verified: `systemctl show -p ExecStart user@1000.service` non-empty; `user@1000.service` active; greeter alive (`sddm-greeter-qt6`); the owner logged in — session 21 (`lars`, `seat0`, `tty2`, class `user`) with `niri --session`, `niri-session-manager` and three `quickshell` processes running.

**This repair dies at the next reboot** (`/run` is tmpfs): the durable fix is the deploy.

## Fix and gate in tree

- `audio.nix`: the same entry now carries `overrideStrategy = "asDropin"`, which renders `user@1000.service.d/overrides.conf` instead of a unit file (verified: `config.systemd.services."user@1000".overrideStrategy` = `asDropin`; the nixpkgs renderer symlinks `asDropin` entries into `<unit>.d/overrides.conf`).
- `modules/nixos/services/systemd-shape-audit.nix` (host-side class 11): asserts every `user@<uid>` entry in `systemd.services` is `asDropin`, with the failure mode in the message. The delegated ten-class audit from `nixos-modules` did not cover instance-vs-template shadowing; this one does.
- Docs: `docs/agents/desktop.md` "The user-manager unit must stay a drop-in" (diagnosis commands + the `/run` repair recipe), an `AGENTS.md` critical-rule bullet, and the existing audio-RT TODO row rewritten so it names `asDropin` and the "`user@1000.service` must NOT exist" check.

## Not fixed here (observed while triaging)

- `linger-users.service` fails every boot with `loginctl: Could not enable linger: Exec format error` — its ExecStart points at something that is not an executable script (own row).
- `node_exporter` cannot read `/var/lib/prometheus-node-exporter/textfile_collectors/parca.prom` (permission denied on every scrape) — the parca textfile collector's ownership, own row.
- ~10 units failed at boot (pre-existing list: catalog-inventory-sync, inboxclean-sync, pim-sync, post-crash-calm-gate, rust-cache-*, service-health-check, system-health-metrics).
- The post-reboot IO storm (io PSI some avg10 50-60 %, guard trips at 21:39 and 22:14) is why the deploy is not landing this minute: the entry gates refuse a trip-recent window, and freeze #40 is the evidence for not forcing one.

## Next

1. Deploy once the box is calm (`nix run .#deploy`; the guard-trip gate clears 60 min after the last trip). The battery must be green through §11 — the two stale vendorHashes found earlier today are repaired in tree.
2. After the deploy: `/etc/systemd/system/user@1000.service` must be absent, `user@1000.service.d/overrides.conf` present, `LimitRTPRIO` 95, and the `/run` repair drop-in removed.
3. Next reboot then proves the durable shape (and the audio RT question from the existing TODO row).
