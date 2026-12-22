# Eval-time audit: the PasteBot-parity surface (2026-10-15) — the pickers that
# replace PasteBot on macOS: niri binds + the pasteSnippets DMS launcher
# plugin (github:LarsArtmann/dms-paste, extracted from this tree 2026-10-16) —
# must survive refactors.
#
# Why this exists: the whole feature is the blocker-removal for switching fully
# to NixOS. Unlike ports or systemd shapes, NOTHING else would notice if a
# refactor renamed, repointed, or dropped "Mod+Shift+C" — the bind is a stringly
# key inside a freeform attrset, and a silent regression surfaces only the day
# the user reaches for the picker and it is not there. This audit pins the bind
# KEYS and their full spawn ARGV (a repointed Mod+Shift+C that opens the
# calculator instead of the snippets picker is exactly the guarded class).
#
# Trigger single-sourcing (2026-12-07): a spotlight bind is correct only while
# its last argv element equals the trigger the TARGET PLUGIN's own plugin.json
# declares. Restating that string here is how the coupling rots in silence — a
# trigger rename upstream would leave both sides' own tests green while the
# picker goes dead (dms-paste's plugin-contract test pins manifest-vs-component,
# never manifest-vs-consumer). So for a plugin delivered as a SOURCE PATH the
# trigger is READ from `plugins.<key>.src/plugin.json` at eval, the bind's argv
# is compared against it, and the manifest `id` is checked against the
# registration key (DMS writes the enabled flag under the manifest id, so a
# mismatch leaves the plugin silently never enabled — docs/agents/desktop.md).
# An entry carries a literal `trigger` ONLY for a plugin delivered as a
# package/derivation: its manifest sits behind IFD (`builtins.readFile` on a
# derivation), and this fleet's eval guards must never depend on a build, so
# those third-party triggers stay pinned here by hand — and the pin is checked
# against the manifest the moment one becomes readable, so it cannot drift
# quietly. LIFT for the third-party pair (dms-emoji-launcher, dms-calculator):
# deliver them as source paths instead of fetchFromGitHub derivations, or add a
# build-time check that reads the realised manifests.
#
# Enforcement surface: NixOS toplevel eval — fires on every
# `nix flake check`, `nix eval`, and deploy build.
#
# Scope: only home-manager users running DankMaterialShell — the pickers are
# DMS-dependent, so DMS-enabled users are exactly where the surface must exist.
# (Filtering on programs.niri.enable is WRONG: niri-wrapped.nix never sets it —
# the enable lives at the NixOS level — so an enable-based filter silently
# matches nobody and the audit grows no teeth; caught by CASES=pastebot
# negative tests, 2026-10-16.) home-manager is absent on HM-less hosts
# (rpi3-dns) and in the flake-parts eval context — `or { }` guards both.
#
# Deliberate changes (moving a bind, replacing the snippets plugin, retiring the
# feature): update this module IN THE SAME CHANGE — the failure message is the
# tripwire, not an obstacle. Verify both directions via
# `CASES=pastebot bash scripts/negative-test-lints.sh`.
{
  flake.nixosModules.pastebot-parity-audit =
    {
      config,
      lib,
      ...
    }:
    let
      # ---- the surface ------------------------------------------------------
      # Pickers whose argv never changes: no plugin trigger is involved.
      clipboardArgv = [
        "dms"
        "ipc"
        "call"
        "clipboard"
        "toggle"
      ];
      fixedBinds = {
        # Clipboard history picker (PasteBot cmd+shift+V equivalent) plus its
        # secondary entrypoint.
        "Mod+Shift+V" = clipboardArgv;
        "Alt+C" = clipboardArgv;
      };

      # Spotlight pickers: bind -> the plugin whose manifest owns the trigger.
      # `trigger` is the hand-pinned form for derivation-delivered plugins; omit
      # it for a source-path plugin and the manifest supplies it.
      spotlightBinds = {
        # Snippets picker (PasteBot cmd+shift+C equivalent) — ":s" comes from
        # the dms-paste plugin's own plugin.json.
        "Mod+Shift+C" = {
          # Key = the dms-paste manifest id (camelCase since its 2026-12-20
          # rename); DMS keys the enabled flag by manifest id, so this must
          # equal the registration key in dms-paste's module.nix.
          plugin = "pasteSnippets";
        };
        # Emoji picker (github:devnullvoid/dms-emoji-launcher, rev-pinned in
        # quickshell.nix).
        "Mod+period" = {
          plugin = "dms-emoji-launcher";
          trigger = ":e";
        };
        # Calculator (github:rochacbruno/DankCalculator, rev-pinned) —
        # displaced off Mod+Shift+C by the snippets picker.
        "Mod+Ctrl+C" = {
          plugin = "dms-calculator";
          trigger = "=";
        };
      };

      spotlightArgv = trigger: [
        "dms"
        "ipc"
        "call"
        "spotlight"
        "toggleQuery"
        trigger
      ];

      # ---- manifest reading -------------------------------------------------
      # A plugin delivered as a source path (string or path) is readable at eval
      # without IFD. A derivation src yields null, and the caller must then carry
      # a literal trigger: an unverifiable coupling is never a passing coupling.
      readManifest =
        src:
        if !(builtins.isString src || builtins.isPath src) then
          null
        else
          let
            file = src + "/plugin.json";
          in
          if builtins.pathExists file then builtins.fromJSON (builtins.readFile file) else null;

      showOrNone = value: if value == null then "(none)" else toString value;

      # ---- assertions -------------------------------------------------------
      userAssertions =
        user: uc:
        let
          binds = (uc.programs.niri.settings or { }).binds or { };
          plugins = (uc.programs.dank-material-shell or { }).plugins or { };

          bindOf = bind: binds.${bind} or null;
          spawnOf =
            bind:
            let
              b = bindOf bind;
            in
            if b == null then null else (b.action or { }).spawn or null;

          actualOf =
            bind:
            let
              b = bindOf bind;
              spawn = spawnOf bind;
            in
            if b == null then
              "(bind absent)"
            else if spawn == null then
              "(bind present, action is not a spawn: ${
                lib.concatStringsSep ", " (builtins.attrNames (b.action or { }))
              })"
            else
              lib.concatStringsSep " " spawn;

          fixHint = ''
            Fix: restore the wiring in platforms/nixos/desktop/niri-wrapped.nix, or — for a
            deliberate change — update this audit in the SAME change
            (modules/nixos/desktop/pastebot-parity-audit.nix).'';

          fixedLegs = lib.mapAttrsToList (bind: argv: {
            assertion = spawnOf bind == argv;
            message = ''
              pastebot-parity-audit: niri bind '${bind}' for user '${user}' is missing or
              repointed (expected: ${lib.concatStringsSep " " argv}, got: ${actualOf bind}).
              This bind is a PasteBot-parity picker entrypoint — dropping or repointing it
              silently removes the feature that unblocked the NixOS switch.
              ${fixHint}'';
          }) fixedBinds;

          spotlightLegs = lib.concatLists (
            lib.mapAttrsToList (
              bind: spec:
              let
                registered = builtins.hasAttr spec.plugin plugins;
                manifest = readManifest ((plugins.${spec.plugin} or { }).src or null);
                manifestTrigger = if manifest == null then null else manifest.trigger or null;
                manifestId = if manifest == null then null else manifest.id or null;
                literal = spec.trigger or null;
                # The manifest wins whenever it is readable; the literal only
                # carries a derivation-delivered plugin.
                expectedTrigger = if manifest != null then manifestTrigger else literal;
                expectedArgv = if expectedTrigger == null then null else spotlightArgv expectedTrigger;
                expectedText =
                  if expectedArgv == null then
                    "(unverifiable: no manifest and no pinned trigger)"
                  else
                    lib.concatStringsSep " " expectedArgv;
              in
              [
                {
                  assertion = registered;
                  message = ''
                    pastebot-parity-audit: the '${spec.plugin}' DMS launcher plugin is not
                    registered for user '${user}' (programs.dank-material-shell.plugins lacks
                    that key), so the '${bind}' picker is dead.
                    Fix: restore programs.dms-paste.enable in
                    platforms/nixos/desktop/quickshell.nix (the dms-paste home module wires
                    the registration), or — for one of the rev-pinned community plugins —
                    restore its `plugins.<key>` entry there. Update this audit instead if
                    the picker was deliberately retired.'';
                }
              ]
              ++ lib.optionals registered [
                {
                  assertion = expectedTrigger != null;
                  message = ''
                    pastebot-parity-audit: cannot verify the '${spec.plugin}' trigger for
                    user '${user}': its manifest is unreachable at eval (derivation src —
                    reading it would be IFD) and this audit pins no literal `trigger`.
                    Either deliver the plugin as a source path, or add the literal to
                    spotlightBinds in modules/nixos/desktop/pastebot-parity-audit.nix (it is
                    compared against the manifest whenever one becomes readable).'';
                }
                {
                  assertion = literal == null || manifest == null || literal == manifestTrigger;
                  message = ''
                    pastebot-parity-audit: the pinned trigger '${showOrNone literal}' for
                    '${spec.plugin}' disagrees with its manifest '${showOrNone manifestTrigger}' for
                    user '${user}'. The manifest is readable now — drop the literal, or
                    correct it to the plugin's real trigger.'';
                }
                {
                  assertion = manifest == null || manifestTrigger != null;
                  message = ''
                    pastebot-parity-audit: the plugin.json of '${spec.plugin}' declares no
                    `trigger`, so the '${bind}' bind cannot open it. A launcher plugin needs
                    one; a widget plugin has no business on a spotlight bind.'';
                }
                {
                  assertion = manifest == null || manifestId == spec.plugin;
                  message = ''
                    pastebot-parity-audit: plugin.json declares id
                    '${showOrNone manifestId}' for '${spec.plugin}', but the plugin is
                    registered under that key for user '${user}'. DMS keys the enabled flag it
                    writes by manifest id, so a mismatch leaves the plugin silently switched
                    off while the bind still fires.
                    Fix: make the registration key in
                    platforms/nixos/desktop/quickshell.nix (or the plugin's own module) equal
                    the manifest id, or fix the manifest's id to the key.'';
                }
                {
                  assertion = expectedArgv == null || spawnOf bind == expectedArgv;
                  message = ''
                    pastebot-parity-audit: niri bind '${bind}' for user '${user}' is missing
                    or repointed (expected: ${expectedText}, got: ${actualOf bind}).
                    A bind that opens the wrong action or trigger is invisible to
                    presence-only guards — which is exactly what this audit guards.
                    ${fixHint}'';
                }
              ]
            ) spotlightBinds
          );
        in
        fixedLegs ++ spotlightLegs;

      dmsUsers = lib.filterAttrs (_user: uc: (uc.programs.dank-material-shell or { }).enable or false) (
        config.home-manager.users or { }
      );
    in
    {
      config.assertions = lib.concatLists (lib.mapAttrsToList userAssertions dmsUsers);
    };
}
