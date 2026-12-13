# No desktop after the 2026-12-12 reboot: a full `user@1000.service` shadowed the user-manager template

> Status: root-caused, live-repaired (runtime drop-in), fixed in tree, **DEPLOYED 2026-12-13 02:16 (generation system-1046) and verified live**. In tree: `modules/nixos/desktop/audio.nix` (`overrideStrategy = "asDropin"`), `modules/nixos/services/systemd-shape-audit.nix` (host-side class 11), `docs/agents/desktop.md`, `AGENTS.md`, `docs/todo/desktop.md`.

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

## Deploy (2026-12-13 01:54 to 02:16, generation `system-1046`) and verification

`DEPLOY_FORCE_PRESSURE=2 nix run .#deploy` (owner instruction: deploy asap; the guard-trip window was still open and the storm never dropped below the 20 % gate). Battery **154 passed, 6 warnings, 0 failed** — the first green battery in days, §11 included. It took four more upstream breakages to get the toplevel to build, all from today's lock waves and all repaired in tree:

- `tracking-papers`: floated 18250df6 → adb22da (the locked rev had REMOVED the web server our module needs) — but its flake's `vendorHash` no longer matches the module's `go.mod`, so `go build -mod=vendor` refuses the pair. Shimmed in the only consumer (`supplements-weekly-print.nix`, which also re-calls upstream's `print-supplements-weekly` recipe against the shimmed CLI): probed `got sha256-kVRWFARY…`. `lib.getExe'` replaces `lib.getExe` in the web module (upstream's package has no `meta.mainProgram`).
- `projects-management-automation`: floated fec44c0f → 369160da (its parent bumps `go-atomic-write`, which is exactly the `WriteFuncWithPerm` symbol the old rev's vendored `go-flightrecorder` needed), re-shimmed to `sha256-JknSBOcCe…` on BOTH surfaces (`lib/lars-packages.nix` + the module).
- `cqrs-bench` (go-cqrs-lite input): first shim, `sha256-Am8g+M3YCY…`.
- `branching-flow`: shim DROPPED — the FOD's `got` now equals upstream's bake.

Post-switch: the activation hung on `bank-sync-qonto-import.service` (another 15-minute oneshot in `multi-user.target`, started fresh by the transaction); stopped by hand, the switch finished. `✓ Boot-entry anchored` at 02:15, profile `system-1046-link` == `/run/current-system` == `gwmrnh4fgqqsmk4rpb99bslniwxg6z16` at 02:20.

Verified live: `/etc/systemd/system/user@1000.service` ABSENT, `user@1000.service.d/overrides.conf` present, `ExecStart=…/systemd --user` (template), `LimitRTPRIO=95`, `Wants`/`After` rtkit-daemon; `user@1000.service` and `display-manager` active; one `niri --session` and five quickshell processes. The `/run` repair drop-in is removed and `daemon-reload` re-proved the /etc shape. Also fixed live while verifying: `parca.prom` was `0600 parca:parca`, so node-exporter logged a permission error every scrape (4527 journal lines/min — the deploy's service-sanity FAIL); `chmod 0644` stopped it, the module-side ownership fix is queued. `dms.service` restarted for the unowned-polkit-agent FAIL.

Post-deploy smoke FAILs left (all pre-existing or other sessions' work, none from this change): llama-chat router has a model loaded at rest (Qwen4 swap, in tree, undeployed shape), bank-sync sync errors (13-day row), InboxClean dashboard body empty, and the polkit-agent slot (dms restarted; re-probe on the next login).

## Next

1. Next reboot proves the durable shape: the drop-in must still be the only `user@1000` artifact, the desktop must come up, and field 41 of the PipeWire `data-loop` thread must read `2` (the audio-RT question; `LimitRTPRIO=95` is already live).
2. `parca.prom` ownership: give the parca textfile writer a `0644` mode in the module (runtime chmod is lost at the next write).
3. Report the three upstream breakages to their repos (tracking-papers vendorHash + missing `meta.mainProgram`, pma/go-atomic-write pairing, cqrs-bench hash); drop the shims when upstream bakes the `got` values.
