# ActivityWatch permissions (macOS)

`tcc-profile.mobileconfig` grants **Accessibility** to `net.activitywatch.ActivityWatch`.
That grant is what lets `aw-watcher-window` read window titles; without it the watcher
records only idle/AFK data. nix-darwin cannot apply a TCC grant (no MDM here), so the
profile is installed by hand, once per machine:

```bash
tccutil reset All net.activitywatch.ActivityWatch   # drop a stale or denied entry first
open tcc-profile.mobileconfig                        # System Settings -> Install
```

Then confirm the entry under **System Settings → Privacy & Security → Accessibility**.

The watchers themselves are declared in `platforms/darwin/services/launchagents.nix`
(the app is a Homebrew cask app bundle, `aw-qt --no-gui`, plus the nix-managed
`aw-watcher-utilization`). That launch-agent pair replaces the retired
`install-utilization.sh` (a pip install), and `fix-permissions.sh` is fully covered by
the two commands above.

Migrated out of `legacy/activitywatch/` on 2026-12-07.
