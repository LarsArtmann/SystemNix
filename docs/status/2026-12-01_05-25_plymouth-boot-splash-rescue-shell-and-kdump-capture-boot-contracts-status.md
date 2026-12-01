# Plymouth boot splash, with the rescue shell and the kdump capture boot pinned (status 2026-12-01 05:30)

**Scope.** One owner request in one session: "Add plymounth for emergency recovery". It became
`platforms/nixos/system/boot-splash.nix` (evo-x2 only), two audit allowlist entries, a third node
in the kdump VM test, a `bootsplash` group in `scripts/negative-test-lints.sh`, a bullet block in
`docs/agents/systemd.md`, two rules in `docs/services/kdump-capture-path.md`, a FEATURES row, a
CHANGELOG entry, this report and two library rows. **Nothing is deployed.** The change is live only after `nix run .#deploy`
AND the next boot. Pins: nixpkgs lock `e713fda5` at the last evals (it moved twice during the
session from `78cc855f`; plymouth stayed `26.134.222` at store path `bhlwjrvf`); SystemNix HEAD
is whatever the auto-commit daemon batched (`git log -- platforms/nixos/system/boot-splash.nix`,
first commit `d9a37067e`; every intermediate state of the file rode a heuristic commit).

## What the request closes, and what it does not

- The journal line that motivated it, `rescue.service: Unable to locate executable 'plymouth': No
  such file or directory` (last 2026-11-29 14:17:08 in capture boot `40396d10`; the same for
  `emergency.service` during freeze #51), was harmless: systemd ignores a `-`-prefixed missing
  executable, so the rescue and emergency shells started, and the shells authenticate against a
  root password that is set (`/etc/shadow` carries a hash, read 2026-12-01, privilege: sudo).
- With `boot.plymouth.enable`, nixpkgs' plymouth module replaces that line by an UNPREFIXED
  `plymouth quit --wait` (`preStartQuitFixup`). Measured on 26.134.222 with no daemon running:
  `plymouth quit --wait` exits 1, `plymouth --wait quit` exits 0 (no stderr either way). A failed
  `ExecStartPre` is a failed unit: nixpkgs' line would have left NO rescue shell in exactly the
  boots that never showed a splash, the kdump capture boot among them. The module restores
  upstream's exact `-${plymouth} --wait quit` in the system and the initrd (eval assertion).
- The splash hides the boot log by one keypress: `Esc` toggles plymouth's details view, `Ctrl+Alt+F2`
  stays the kernel console (`console=tty2`). Theme `bgrt` is the firmware logo (`/sys/firmware/acpi/bgrt/image`
  exists on this board). No `--retain-splash`: a frozen splash would hide a failed SDDM.
- The kdump capture boot kexec-loads the same initrd into a 512 MiB kernel and boots it into
  `rescue.target`; a plymouthd there re-initialises the GPU in a one-CPU kernel and, with
  `--attach-to-session`, redirects the rescue console into its own log. Every plymouth unit
  therefore carries `ConditionPathExists=!/proc/vmcore` in the system and the initrd (two eval
  assertions), and a build-time gate in `system.extraDependencies` fails the build when the
  plymouth package ships a unit the module does not list (the package ships 12: 11 services and
  one path; both lists in the module cover them).

## Verified here (logs under `~/.cache/plymouth/`)

- Eval, real tree: `nix eval --impure --json --expr` over `nixosConfigurations.evo-x2.config`
  rc 0 at 05:02 and again after the formatter pass at 05:35 (`eval1.json`, `eval1.final.json`): toplevel `drvPath` evaluated, so every assertion ran including
  the three new ones; `system.extraDependencies` holds the gate derivation; rendered drop-ins:
  `rescue.service` / `emergency.service` `ExecStartPre=` + `ExecStartPre=-…/plymouth --wait quit`
  (system and initrd), `ConditionPathExists=!/proc/vmcore` on `plymouth-quit`, `plymouth-start`,
  `systemd-ask-password-plymouth.path` (system) and on the initrd's `plymouth-start`,
  `plymouth-switch-root`, `plymouth-switch-root-initramfs`. No new eval warning (the stray-unit
  audit lists `plymouth-start` no more: allowlisted with its reason).
- Negative probe: `extendModules` with one system guard and one initrd guard forced to
  `/proc/whatever` and `rescue.service`'s `ExecStartPre` forced elsewhere: rc 1, the three
  "boot-splash:" assertions fire (`eval2.err`).
- Negative-test harness, `CASES=bootsplash bash scripts/negative-test-lints.sh`: 2 passed, 0 failed
  at 05:29 to 05:32 (`neg.log`): `guard-dropped` (system guards stripped) and
  `unprefixed-quit-line` (nixpkgs' `plymouth quit --wait` put back in front of upstream's line)
  both throw their assertion marker.
- Tree-wide `checks.x86_64-linux.statix` and `.deadnix` rc 0 at 05:34 (`lints.log`); the
  pre-commit shell audits on the touched files: nullglob fail=0 (8 pre-existing warnings, none in
  `boot-splash.nix`), serviceconfig-merge fail=0, shellcheck clean on `negative-test-lints.sh`;
  `nix fmt -- --fail-on-change` on every touched file: 0 changed after one alejandra pass on the
  module.
- Gate built: `/nix/store/ppcral6pww6xi6wmjsry4k9vkrkmq0id-plymouth-capture-boot-guard` (first
  attempt failed: the builder wrote no `$out`; fixed with `touch "$out"`). Its shell loop was
  also run by hand against the package: the shipped units equal the module's lists.
- Initrd, same tree, plymouth on vs `boot.plymouth.enable = mkForce false` (`build3.out`,
  `build4.out`, lists `splash.list` / `base.list`): 66,978,730 → 73,512,088 bytes compressed
  (+6,533,358, +9.8 %); unpacked main cpio file bytes 119.91 → 137.11 MiB (+17.2 MiB; +378
  entries, plymouth 2.16 MiB, cairo/pango/freetype/fontconfig &c. 11.34 MiB).
- Host capture-boot ledger, `/var/crash/20261129-141702/capture-boot-dmesg.txt` and
  `capture-boot-meminfo.txt` (world-readable): `Memory: 346804K/524472K available (… 153684K
  reserved …)` before the unpack, `Freeing initrd memory: 65452K`, the sysctl guard's skip lines
  reach kmsg at 7.4 to 8.5 s; `MemTotal 448064 kB`, `MemAvailable 62808 kB` at uptime 16.62 s.
- VM `checks.x86_64-linux.kdump-capture-boot` (`nix build .#checks.x86_64-linux.kdump-capture-boot --no-link -L`),
  final run 05:34 to 05:38 rc 0, 0 failed subtests (`vmtest5.log`; two earlier runs after the
  node's journal override was dropped agree, `vmtest3.log`, `vmtest4.log`):
  - node `splash` (fixed + boot-splash, 384M reservation): main boot starts `Show Plymouth Boot
    Screen` at 1.4 s, quits at 9.5 s, reaches multi-user.target, `systemctl cat` shows the guard
    and the `-` line, `/var/lib/plymouth/boot-duration` is non-empty (plymouthd ran through to
    its quit). After `echo c > /proc/sysrq-trigger`: `/var/crash/<ts>/vmcore-dmesg.txt` with the
    panic line, `capture-boot-dmesg.txt` with no `Initramfs unpacking failed`, no `Started …
    Plymouth` line, and the guard's trail `Forward Password Requests to Plymouth skipped, unmet
    condition check ConditionPathExists=!/proc/vmcore`; capture-boot `MemTotal 330804 kB,
    MemAvailable 241488 kB` (node `fixed` at 256M in the same run: `202572 kB, 108880 kB`).
  - The run before, with `splash` at the default 256M (`vmtest.log`, rc 1): `/var/crash` empty.
    A debug run with the capture kernel's console on serial (`dbg.log`) shows why:
    `Memory: 148388K/262164K available (… 106468K reserved …)`, `Freeing initrd memory: 35096K`,
    `Initramfs unpacking failed: write error` at 1.23 s, then `Failed to write /etc/machine-id:
    No space left on device` and unit files missing. The VM initrds: `fixed` 28,903,837 bytes
    compressed / 73.5 MiB unpacked, `splash` 35,934,899 / 90.7 MiB.

## What the numbers say about evo-x2 (computed, not measured)

With the splash initrd the capture kernel has about `346804K - 6533K` = 339,700K available before
the unpack. The unpack needs 147,369K of file bytes plus roughly 5 MB of page rounding while the
73,512K image is still resident: about 114,000K free when the unpack ends (baseline about
151,000K). The VM died with about 14,000K left at that point. That is the margin the first real
capture after the splash has to confirm; `boot.crashDump.reservedMemory` stays at 512M.

## Not verified (needs the deploy and a boot)

- That the splash shows on the real panel (bgrt on this firmware, amdgpu in the initrd) and that
  SDDM takes tty1 over cleanly at the greeter.
- That the capture boot on the host survives the bigger initramfs (above).
- `Esc` details view and `Ctrl+Alt+F2` during the splash on the real keyboard.

Protocol after the deploy and the first boot: firmware logo on tty1 from the initrd until the
greeter; `journalctl -b -u rescue -u emergency` has no `Unable to locate executable 'plymouth'`;
`systemctl cat rescue.service` shows `ExecStartPre=-…/plymouth --wait quit`; after the next
capture, `/var/crash/<ts>/capture-boot-dmesg.txt` carries the `Forward Password Requests to
Plymouth skipped` line and no `Initramfs unpacking failed`, and `capture-boot-meminfo.txt`
`MemAvailable` is read against 62808 kB. If the unpack fails there: `boot.crashDump.reservedMemory
= "640M"` funds it (128 MiB of 124 GiB), or `boot.plymouth.enable = false` in the module.

## §f Follow-ups

**Harvest log:** both follow-ups landed as library-only rows that cite this report (`docs/todo/desktop.md`, `docs/todo/stability.md`); none went into the queue, because `[blocked:deploy]` and `[watch]` rows are not harvested by the pool (the routing rules at the top of `TODO_LIST.md`). Nothing was left deliberately unharvested.

- `docs/todo/desktop.md`: verify splash, SDDM hand-over and the journal line on the first boot
  that carries the module (`[blocked:deploy]`).
- `docs/todo/stability.md`: read the first capture's evidence against the pre-splash numbers
  (`[watch]`).

## Session notes for the next editor

- `cache.nixos.org` did not resolve twice (SERVFAIL on `dualstack.n.sni.global.fastly.net`,
  04:3x and 05:02); a `nix shell` during the first window fell back to source builds.
- Audit `allow` lists are defaults, not bases: defining `services.io-tier-coverage-audit.allow`
  from another module replaced the whole census (the whole default census, 82 units, as false offenders) until the two entries moved
  into the list in the audit module.
- `services.journald.extraConfig` is a hard assertion failure in this nixpkgs;
  `services.journald.settings.Journal.Storage` replaces it.
- A test node cannot override a `defaults` value at default priority
  (`boot.crashDump.reservedMemory`): `pkgs.lib.mkForce`.
- `crash_cycle` prints nothing from the capture kernel unless `console=ttyS0` is in
  `boot.crashDump.kernelParams`; the default capture command line has no console.
