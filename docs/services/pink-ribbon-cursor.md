# Pink ribbon cursor

A fluffy pink bow that follows the pointer. It shows while the clock is inside
a window (19:00 to 21:00 or 01:00 to 03:00 local time) and while the pointer
moves faster than 1400 px/s, and it fades out 600 ms after the last fast sample.
The bow hangs to the lower right of the pointer tip; the pointer itself stays
clickable through a hole probe.

Upstream: `github:LarsArtmann/pink-ribbon` (public, the module, the artwork and
the Go tracker). SystemNix wrapper:
`modules/nixos/desktop/pink-ribbon-cursor.nix` (imports the upstream module
only). Enabled at `services.pink-ribbon-cursor.enable = true` in
`platforms/nixos/system/configuration.nix`.

## Shape

| Part      | Where                                                                                                                                                                                                                                         |
| --------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Options   | `services.pink-ribbon-cursor` (upstream): `enable`, `style` (satin/plush), eleven `settings`, `package`, `allowMissingInputGroup`, `extraServiceConfig`                                                                                       |
| User unit | `pink-ribbon-cursor.service`, `wantedBy = graphical-session.target`, hardened upstream (NoNewPrivileges, PrivateTmp, kernel and cgroup protection, `RestrictAddressFamilies` AF_UNIX + AF_NETLINK, `MemoryMax = 256M`, `StartLimitBurst = 5`) |
| Tracker   | Go, cgo against libinput; reads unaccelerated pointer deltas on `seat0`, integrates them the way niri does, prints one JSON line per change                                                                                                   |
| Overlay   | Quickshell (`WlrLayershell` on the overlay layer, namespace `pink-ribbon:cursor`, `ExclusionMode.Ignore`, no keyboard focus)                                                                                                                  |
| Artwork   | Nix-generated SVG rendered by librsvg into 12 frames of 320x272 plus `meta.json`, two styles                                                                                                                                                  |

## Live state

- In tree 2026-12-16; deployed with the generation of the same day (see
  `readlink /run/current-system`).
- The first deploy after the module lands does not start the unit on a live
  session. Start it once:
  `env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus systemctl --user start pink-ribbon-cursor.service`

## Verify

```sh
env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus \
  systemctl --user status pink-ribbon-cursor.service
env XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus \
  journalctl --user -u pink-ribbon-cursor --since "-5 min" -o cat | head -40
```

The journal shows `[pink-ribbon] tracker: <n> device(s)` and, with `debug` on,
a tick every two seconds (`tick shown <bool> state <n> probe <full|hole|off>
known <bool> at <x>,<y> screen <name>`). `state 0` outside a clock window is
expected: the overlay still runs, so a bow can appear on fast motion.

To see the bow live outside a window, build a launcher whose window contains
now and run it as a transient unit, then crop a screenshot around the pointer
(the recipe is in the upstream `AGENTS.md`, "Testing by hand"; crop before
viewing, the screen is the owner's).

## Traps

- The unit needs a user in the `input` group (the module asserts it; `lars` is
  in it at `platforms/nixos/system/configuration.nix`).
- A switch does not start a newly added user unit: start it by hand once.
- The overlay is a layer-shell surface, so a window rule cannot match it. The
  niri config keeps it out of screencasts with a `layer-rule` on its namespace
  (`platforms/nixos/desktop/niri-wrapped.nix`); screenshots still capture it.
- Absolute pointer devices (touchscreen, tablet) are not integrated: the
  tracker drops its estimate on every absolute event and the probe recovers.
- Only the `flat` acceleration profile is mirrored; the hole probe corrects
  the estimate within milliseconds of any pointer entry.
- The launcher wrapper carries the settings as environment variables
  (`--set`), so a systemd drop-in cannot retune it: use
  `services.pink-ribbon-cursor.settings` (or `.override { settings = ...; }`)
  and redeploy.
