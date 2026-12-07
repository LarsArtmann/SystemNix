# Sublime Text user config (macOS)

The owner's Sublime Text 4 `Packages/User` files, kept for restore on a fresh Mac.

They are deliberately **not** deployed by home-manager: Sublime rewrites these files
whenever a setting changes, and a symlink into the read-only nix store would make every
save fail. Sublime is registered as the handler for text/markdown/json/yaml/toml/d2
files (`platforms/darwin/system/activation.nix`), so a restore here is worth doing.

```bash
DEST="$HOME/Library/Application Support/Sublime Text/Packages/User"
mkdir -p "$DEST"
cp Preferences.sublime-settings "Package Control.sublime-settings" "Default (OSX).sublime-keymap" "$DEST/"
```

`Package Control.sublime-settings` carries the installed-package set, so Package
Control re-installs the plugins once Sublime restarts.

Migrated out of `legacy/sublime-text/` on 2026-12-07 (its `sublime-text-sync.sh` never
existed in this repo).
