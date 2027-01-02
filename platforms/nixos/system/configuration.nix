{
  config,
  pkgs,
  nix-ssh-config,
  inputs,
  lib,
  ...
}:
let
  inherit (import ../../../lib/default.nix lib) ports extensionIds;
  inherit (import ../../common/browser-extensions.nix) keePassXcBrowserSettings;
  theme = import ../../common/theme.nix;

  # visionreviewd's model: the llama-vlm server alias and the daemon's
  # config read one id, so the daemon cannot name a model the server does
  # not serve.
  visionreviewdModel = "gemma-4-e4b-uncensored";

  # Website-fleet sites reviewed by visionreviewd: site name → live URL.
  # Mirrors the vision-review-agent repo's docs/activation/
  # visionreviewd-websites-17.json (sourceURLs + per-site screenshot globs
  # are both derived from this one list). Screenshots land under
  # ~/.local/share/vision-review-agent/screenshots/<site>/ via
  # scripts/shoot-sites.sh.
  visionreviewdSites = {
    art-dupl = "https://art-dupl.lars.software";
    cleanwizard = "https://cleanwizard.lars.software";
    cmdguard = "https://cmdguard.web.app";
    dynamicmarkdown = "https://dynamicmarkdown.lars.software";
    emeet-pixyd = "https://emeet-pixyd.lars.software";
    atomicwrite = "https://atomicwrite.lars.software";
    branded-id = "https://branded-id.lars.software";
    errorfamily = "https://errorfamily.lars.software";
    filewatcher = "https://filewatcher.lars.software";
    go-output = "https://go-output.lars.software";
    go-workflow-auditlog = "https://go-workflow-auditlog.lars.software";
    gogenfilter = "https://gogenfilter.lars.software";
    md-go-validator = "https://md-go-validator.lars.software";
    do-auditlog = "https://do-auditlog.lars.software";
    typespec-asyncapi = "https://typespec-asyncapi.web.app";
    templcomponents = "https://templcomponents.lars.software";
    learnings = "https://lars-learnings.web.app";
  };
in
{
  imports = [
    # Import common packages shared with macOS
    ../../common/packages/base.nix
    ../../common/packages/fonts.nix
    ../../common/locale.nix
    # Fleet minimum package set (github:LarsArtmann/nix-base). GUI bundle off
    # helium because SystemNix wraps helium itself in common/packages/base.nix.
    inputs.nix-base.nixosModules.default
    # Shared cross-platform environment variables. Darwin has imported this
    # file since the platform split; NixOS never did, so every value in it
    # (DO_NOT_TRACK=1 above all) was declared but never deployed — proven
    # 2026-12-01: neither the evaluated environment.variables nor any
    # generation's /etc/set-environment carried DO_NOT_TRACK, and crush kept
    # resolving data.charm.land for its PostHog batch. Side effects, both
    # checked at eval: EDITOR becomes micro (micro is installed in
    # common/packages/base.nix; programs.nano only mkDefaults nano) and
    # NIX_PATH becomes the file's deliberate flake-only mkForce value. PAGER
    # stays less (same value, programs.less is weaker).
    ../../common/environment/variables.nix
    # Include hardware configuration - essential for NixOS to boot
    ../hardware/hardware-configuration.nix
    # ESSENTIAL MODULES FOR FUNCTIONAL DESKTOP
    ./boot.nix
    ./desktop-reclaim-floor.nix
    ./boot-mirror.nix # Samsung 2nd boot disk: /boot-mirror ESP mirror + boot-mirror-sync
    ./boot-splash.nix # Plymouth boot splash + rescue/emergency console hand-over, kept out of the kdump capture boot
    ./binsh-stale-tmp.nix # clears a stale /.bin.tmp directory before NixOS' binsh snippet (failed at every switch 2026-12-19/20)
    # Re-armed 2026-09-29 ~23:40: migrate-journal-hot.sh prepare completed
    # (subvol created, exact-copy verify passed). Run finalize after the deploy
    # carrying this import mounts /var/log/journal.
    ./journal-hot.nix # journald on the Samsung TLC hot tier (doctrine C subvol at /var/log/journal)
    # Migrated 2026-10-01: migrate-caddy-logs-hot.sh prepare completed (exact-copy
    # verify passed). Run finalize after the deploy carrying this import mounts
    # /var/log/caddy.
    ./caddy-logs-hot.nix # caddy access logs on the Samsung TLC (subvol at /var/log/caddy)
    ./networking.nix
    ./local-network.nix
    ./primary-user.nix
    ./dns-blocker-config.nix # DNS blocker: dnsblockd embedded resolver + block page
    ./snapshots.nix # BTRFS snapshots with btrbk
    ./btrfs-health.nix # BTRFS chunk allocation health monitor + GC guard (prevents 2026-06-26 crash)
    ./btrfs-rescue.nix # Rescue snapshot tier outside btrbk retention (glob-delete survivor, 2026-09-12 incident)
    ./backup.nix # Offsite Borg leg to the Hetzner StorageBox (dormant until go-live — docs/services/offsite-borg.md)
    ./scheduled-tasks.nix # Daily scheduled tasks (crush update-providers, etc.)
    ./sudo.nix # Passwordless sudo for wheel group
    ../hardware/amd-gpu.nix
    ../hardware/amd-npu.nix
    ../hardware/bluetooth.nix
    ../../common/nix-settings.nix
  ];

  # Wrap all configuration in config attribute
  config = {
    nix-base = {
      enable = true;
      gui.enable = true;
      gui.helium = false;
    };

    # ── nixpkgs tarball regression: ROOT CAUSE FIX ──────────────────────────
    #
    # The global flake registry at channels.nixos.org contains `exact: true`
    # entries that rewrite ALL nixpkgs refs (nixos-unstable, nixpkgs-unstable,
    # bare nixpkgs) to stale channel tarballs. When `nix flake update` runs, it
    # consults these registry entries and rewrites the flake.lock nixpkgs node
    # from `type: github` to `type: tarball`, breaking evaluation.
    #
    # Layer 1 — Eliminate the source: point flake-registry at a local empty file
    # so Nix NEVER downloads the channels.nixos.org registry with its tarball
    # entries. System + user registries still resolve indirect refs (nixpkgs,
    # home-manager, etc.) without the global registry.
    nix.settings.flake-registry = builtins.toFile "empty-flake-registry.json" ''
      {"flakes":[],"version":2}
    '';

    # Layer 2 — Correct-format system registry overrides. The previous entry
    # used `nix.registry."nixpkgs/nixos-unstable"` which creates
    # `from.id = "nixpkgs/nixos-unstable"` — a COMBINED string that does NOT
    # match the global registry's `from = {id: "nixpkgs", ref: "nixos-unstable"}`
    # format. The explicit `from` field below matches the exact key format.
    #
    # NAMING QUIRK (live-verified 2026-09-30): these entries are keyed by the
    # ATTRNAME (`nixpkgs-nixos-unstable`), and system-registry attrnames are
    # NOT addressable as flake refs — bare `nix eval nixpkgs#go_1_27.version`
    # resolves (1.27.1), but `nixpkgs-nixos-unstable#…` fails "cannot find
    # flake". CI/workflow code must use the bare `nixpkgs#` form, never these
    # attrnames.
    nix.registry.nixpkgs-nixos-unstable = {
      from = {
        type = "indirect";
        id = "nixpkgs";
        ref = "nixos-unstable";
      };
      to = {
        type = "github";
        owner = "NixOS";
        repo = "nixpkgs";
        ref = "nixos-unstable";
      };
      exact = true;
    };
    nix.registry.nixpkgs-nixpkgs-unstable = {
      from = {
        type = "indirect";
        id = "nixpkgs";
        ref = "nixpkgs-unstable";
      };
      to = {
        type = "github";
        owner = "NixOS";
        repo = "nixpkgs";
        ref = "nixpkgs-unstable";
      };
      exact = true;
    };

    # dnsblockd CA is trusted via security.pki.certificates in the dns-blocker module

    # Fix for Home Manager + xdg.portal integration
    environment.pathsToLink = [
      "/share/applications"
      "/share/xdg-desktop-portal"
    ];

    # XDG Desktop Portal for app integration and dark mode preference
    xdg.portal = {
      enable = true;
      extraPortals = [
        pkgs.xdg-desktop-portal-gnome
        pkgs.xdg-desktop-portal-gtk
      ];
      config = {
        common.default = [
          "niri"
          "gnome"
          "gtk"
        ];
      };
    };

    # D-Bus duplicate-name hygiene (2026-10-17): nixpkgs structurally
    # double-registers every package that sits in BOTH
    # environment.systemPackages AND services.dbus.packages — the xdg
    # portal, gnome-keyring, dconf, bluez and blueman modules each add
    # their package to both lists, and services/dbus.nix always registers
    # config.system.path as a servicedir while ALSO linking /share/dbus-1
    # into the system path. dbus-broker then logs "Ignoring duplicate
    # name" at ERROR priority for every such name on every bus start
    # (~40 lines/boot, 2026-10-17 boot journal). Drop exactly those
    # service files from the system-path copy: D-Bus activation keeps
    # working through each package's own <servicedir> entry (same store
    # path, same Exec), and packages that live ONLY in systemPackages
    # (GameMode, nautilus FileManager1, obex-data-server) keep their
    # files untouched.
    #
    # The set is derived from the OWNING module options (not
    # config.services.dbus.packages — reading that option forces
    # config.system.path, whose postBuild embeds extraSetup → infinite
    # recursion, live 2026-10-17). INVARIANT: every package listed here
    # must be one whose module ALSO adds it to services.dbus.packages
    # (own <servicedir> in the generated session.conf — verified against
    # the live 2026-10-17 dump); pruning a package that lacks its own
    # servicedir would kill its D-Bus activation.
    environment.extraSetup =
      let
        dbusPrunePkgs = [
          pkgs.xdg-desktop-portal
        ]
        ++ config.xdg.portal.extraPortals
        ++ lib.optionals config.services.gnome.gnome-keyring.enable [ pkgs.gnome-keyring ]
        ++ lib.optionals config.programs.dconf.enable [ pkgs.dconf ]
        ++ lib.optionals config.hardware.bluetooth.enable (
          [ pkgs.bluez ] ++ lib.optionals config.services.blueman.enable [ pkgs.blueman ]
        );
      in
      ''
        for p in ${toString dbusPrunePkgs}; do
          if [ -d "$p/share/dbus-1/services" ]; then
            for f in "$p"/share/dbus-1/services/*.service; do
              [ -e "$f" ] || continue
              rm -f "$out/share/dbus-1/services/$(basename "$f")"
            done
          fi
        done
      '';

    security.wrappers.fusermount3 = {
      source = "${pkgs.fuse3}/bin/fusermount3";
      owner = "root";
      group = "root";
      setuid = true;
    };

    systemd = {
      # smartd boot resilience: after a crash/wedge the USB DAS can
      # re-enumerate with the kernel's removable flag set — smartd exits
      # status 16 ("no Directive -d removable") and ALL pool-disk SMART
      # monitoring is silently gone (live incident, boot 2026-08-18 06:57;
      # the sysfs flags were back to 0 within hours). smartmontools 7.5
      # rejects '-d sat,removable' as an unsupported device type, so the fix
      # is retry-based: restart on failure until enumeration settles.
      # RestartSec=2min avoids a hot loop while the DAS settles. StartLimit
      # keys are top-level ([Unit] section) per the systemd 261 rule.
      services.smartd = {
        serviceConfig = {
          Restart = lib.mkDefault "on-failure";
          RestartSec = "2min";
        };
        startLimitBurst = 10;
        # Typed in seconds — this NixOS option is an int, not a time-span string.
        startLimitIntervalSec = 600;
      };

      # Portal services must wait for niri compositor to be ready, otherwise they race
      # during live activation (nh os test/switch) when both are restarted simultaneously
      user.units."xdg-desktop-portal-gtk.service.d/after-niri.conf" = {
        text = ''
          [Unit]
          After=niri.service
        '';
      };
      user.units."xdg-desktop-portal-gnome.service.d/after-niri.conf" = {
        text = ''
          [Unit]
          After=niri.service
        '';
      };

      # Home Manager activation can fail transiently during live system activation
      # (nix profile lock, file-in-use conflicts). Retry up to 3 times with 5s delay.
      services.home-manager-lars = {
        startLimitBurst = 3;
        startLimitIntervalSec = 30;
        serviceConfig = {
          Restart = "on-failure";
          RestartSec = "5s";
        };
      };

      tmpfiles.rules = [
        # DMS-optimized 256px copy (54KB vs 4MB original) — DMS + SDDM read this icon
        "L+ /var/lib/AccountsService/icons/${config.users.primaryUser} - - - - ${../../../assets/avatar-dms.png}"
        # Ensure Home Manager profile directory exists (replaces activationScripts)
        "d /nix/var/nix/profiles/per-user/${config.users.primaryUser} 0755 ${config.users.primaryUser} users -"
        # Auto-clean stale nix build sandboxes daily (interrupted builds leak them)
        "d /nix/var/nix/builds 0755 root root 1d -"
        # Age-clean /var/tmp at 14d (2026-10-27 storage audit F5: ~15G of agent
        # debris accumulated — rehearsal trees, boot-evidence scratch, io probes —
        # because NOTHING age-cleans /var/tmp by default and killed sessions leak
        # their scratch. systemd-private-* dirs are per-boot; stale ones are
        # exactly this leak class. House convention: agent artifacts live under
        # ~/.cache/<topic>/, never /var/tmp — this rule is the backstop.)
        "q /var/tmp 1777 root root 14d"
      ];
    };

    # Boot configuration is now handled by ./boot.nix module
    # which provides systemd-boot with proper nvme and Ryzen AI Max+ support

    # User account
    users.users.lars = {
      isNormalUser = true;
      # The UID is pinned because `config.users.users.lars.uid` is null at eval
      # time (isNormalUser assigns the UID at activation, not eval), and
      # `attr or default` does NOT catch null — `toString null` = "" (proven
      # 2026-09-08). Every `${uid}` interpolation (scheduled-tasks.nix
      # notify-failure@ + service-health-check) silently rendered
      # XDG_RUNTIME_DIR=/run/user/ (empty), so notify-send could never reach
      # the session bus and every OnFailure alert fell back to journal-only.
      # Same root cause as boot.nix's hardcoded "user-1000" slice.
      uid = 1000;
      description = "Lars";
      # Declarative pin of the imperative `loginctl enable-linger lars` the
      # box has run on all along (live Linger=yes): always-on user units
      # (quotaboard since 2026-11-25, quickshell.nix) need the user manager
      # up from boot: its LAN vHost is dead at the SDDM greeter otherwise.
      linger = true;
      extraGroups = [
        "networkmanager"
        "wheel"
        "input"
        "video"
        "audio"
        "i2c"
        "render"
        "lp"
        "scanner"
        # Paperless consume-dir scan drops (dir is 2775 paperless:paperless via
        # the paperless-consumer unit's preStart)
        "paperless"
        # sops-nix symlink farm listing (/run/secrets.d is root:keys 0751 —
        # group members may list secret NAMES, never read values: every
        # secret file is 0400 per-owner). The DMS systemnix-sops bar widget
        # counts rendered secrets; without membership its count leg
        # permission-denied into a permanent "0 keys" (superb-v3 S-0006)
        "keys"
      ];
      # INFO: Set password manually with `passwd lars` after installation
      # NOTE: After SSH hardening, password auth will be disabled - you MUST set up SSH keys
      shell = pkgs.fish;
      openssh.authorizedKeys.keys = [
        nix-ssh-config.sshKeys.lars
      ];
      packages = [
        pkgs.firefox
        pkgs.obs-studio
      ];
    };

    # AccountsService avatar for SDDM login/lock screen
    services.accounts-daemon.enable = true;

    programs = {
      obs-studio = {
        enable = true;
        enableVirtualCamera = true;
      };

      # Enable Fish shell system-wide
      fish.enable = true;

      # SearXNG as default Chromium/Helium search engine.
      # LAN access bypasses oauth2-proxy forward-auth via protectedVHost.
      chromium = lib.mkIf config.services.searx.enable {
        extraOpts = {
          DefaultSearchProviderEnabled = true;
          DefaultSearchProviderName = "SearXNG";
          DefaultSearchProviderKeyword = "sx";
          DefaultSearchProviderSearchURL = "https://search.${config.networking.domain}/search?q={searchTerms}";
          DefaultSearchProviderSuggestURL = "https://search.${config.networking.domain}/autocompleter?q={searchTerms}";
        };
      };
    };

    # NetBird mesh VPN client — Phase 2 flip (2026-10-06): setup key in sops
    # (platforms/nixos/secrets/netbird.yaml, provisioned by the pbx
    # netbird-provision reconciler), control plane live on the pbx. The
    # login oneshot enrolls via LoadCredential; the LAN routing-peer router
    # lands on the provisioner's next run after this host shows up as a peer.
    services.netbird-client.enable = true;

    services.ssh-server.bannerText = null;

    # DDC/CI over I2C for the displays: creates the i2c group and gives it
    # /dev/i2c-*. "i2c" sat in lars's extraGroups since 2026-10 without the
    # group ever existing, so every unprivileged ddcutil call failed EACCES
    # and the niri brightness keys always fell through to brightnessctl
    # (found 2026-12-14). The display-telemetry sampler runs in this group.
    hardware.i2c.enable = true;

    # EMEET PIXY webcam auto-activation
    hardware.emeet-pixy = {
      enable = true;
      auto = "tracking-only";
      defaultAudio = "nc";
      user = "lars";
      # Registry-wired (was daemon-default by convention): a re-allocation
      # in lib/ports.nix now flows into the unit env instead of silently
      # proxying to a dead port. Upstream option since v0.5.0.
      port = ports.emeet-pixyd;
    };

    # AMD GPU Support - imported from hardware module
    #
    # Font configuration (cross-platform)
    # Note: Font packages are now imported from common/packages/fonts.nix
    # to avoid duplication across platforms
    # System packages for audio/video codec support
    environment.systemPackages = [
      pkgs.libopus # Opus audio codec for Discord voice support
      # Android platform tools (adb/fastboot). The programs.adb module was
      # removed from nixpkgs: systemd 258 ships the android udev rules with
      # uaccess tags, granting the active seat user device ACLs directly.
      # INTENTIONAL 0.0.0.0:5353 exposure (verified 2026-11-11): any running
      # adb server starts its mDNS backend for wireless-debugging discovery,
      # binding 0.0.0.0:5353 x4 + *:5353 (IPv6). LAN-visible by design — eno1
      # is firewall-trusted and the listener serves Pixel6/webphone-android
      # work (owner-run, not a service). Disable via ADB_MDNS=0 if ever
      # unwanted; adb's 5037 control socket binds loopback only.
      pkgs.android-tools
      # immich-go: the uploader behind scripts/takeout-ingest-photos.sh
      # (Google Photos Takeout -> Immich, Gate G3). The wrapper finds it on
      # PATH. The 2026-11-15 import ran it from an ad hoc `nix shell`; on
      # 2026-12-28 no immich-go was in the store or on PATH, so the wrapper
      # could not run. The locked nixpkgs carries 0.32.0, the version its
      # flags are written for (checked the same day).
      pkgs.immich-go
      # CLI tools replacing hand-installed ~/.local/bin binaries (2026-09-16
      # audit: uv{,x}, shfmt, the `exec bun` node shim, and the raw buildflow
      # binary were manual store-less installs; himalaya/flm artifacts were
      # deleted instead of replaced — dormant/obsolete).
      pkgs.uv
      pkgs.shfmt
      pkgs.nodejs
      # buildflow: NO entry here. It reaches PATH through
      # platforms/common/packages/base.nix (`builtins.attrValues larsPackages`),
      # whose lib/lars-packages.nix declaration is the single source of truth.
      # The raw `inputs.buildflow.packages.<system>.default` used to be listed
      # here as a second surface while the two carried DIFFERENT vendorHash
      # shims; the 2026-11-06 audit showed upstream now bakes the correct
      # 7F+fM3 at ba3cd98, so both resolved to one derivation and the duplicate
      # was pure noise — and while they disagreed it built buildflow TWICE,
      # doubling a go-modules FOD download on every deploy.
      # flm CLI (NPU LLM) REMOVED 2026-12-14 (owner directive: no FastFlowLM\n      # AI on this host, iGPU only; services.fastflowlm.enable is false\n      # since 2026-11-05, so the binary served nothing).
      # qmd — global on-device RAG/hybrid search CLI (BM25 + vectors + LLM
      # rerank) over markdown/code collections; also the binary Crush spawns
      # for the `qmd` MCP server (crushrc). Upstream flake pin — see flake.nix
      # input for why nixpkgs is not followed. Wrapped via pkgs/qmd-gpu.nix:
      # the upstream node-llama-cpp vulkan prebuilt is broken (silent CPU
      # fallback, root-cause header in the package file) — the wrapper
      # patches the plugin + puts bun on the system loader so embed/search
      # inference uses the iGPU instead of ~13 CPU cores.
      (pkgs.callPackage ../../../pkgs/qmd-gpu.nix {
        qmd = inputs.qmd.packages.${pkgs.stdenv.hostPlatform.system}.default;
      })
      # Partitioning for user-run sudo migration scripts (sgdisk). NOT in the
      # system env before 2026-08-22 — the first migrate-clickhouse-xfs.sh
      # prepare run died at "sgdisk: command not found" after stopping the
      # SigNoz stack (sudo's secure PATH hides user-profile tools). Keeping it
      # installed removes the nix-build fallback dependency entirely.
      pkgs.gptfdisk
      # smartctl for manual SMART short/long tests and health reads. smartd
      # monitors via its own service package but never exposed the CLI, so
      # every ad-hoc disk check needed a nix-shell detour.
      pkgs.smartmontools
    ];

    # nix-ld: run dynamically-linked foreign binaries (Jan's self-updating
    # llama.cpp engine downloads, AppImages). Replaces the manual /lib64
    # stub-ld symlink hack (2026-08-28) — the module owns the stub AND sets
    # NIX_LD/NIX_LD_LIBRARY_PATH session-wide. vulkan-loader appended so
    # llama.cpp's libggml-vulkan.so can dlopen libvulkan at runtime (the
    # loader's nixpkgs-patched default ICD paths find RADV in
    # /run/opengl-driver automatically). The nixpkgs jan package is
    # FHS-wrapped and does not need this, but its engine child processes
    # benefit when launched outside the FHS namespace.
    programs.nix-ld = {
      enable = true;
      libraries = [ pkgs.vulkan-loader ];
    };

    fonts.fontconfig.defaultFonts = {
      monospace = [
        theme.font.mono
        "Noto Sans Mono"
      ];
      sansSerif = [
        "DejaVu Sans"
        "Noto Sans"
      ];
      serif = [
        "DejaVu Serif"
        "Noto Serif"
      ];
      emoji = [ "Noto Color Emoji" ];
    };

    # Experimental features
    # Note: Nix settings now imported from common/core/nix-settings.nix

    # System state version
    system.stateVersion = "25.11";

    # visionreviewd daemon config — generated from visionreviewdSites (above).
    # No secrets inside (loopback llama-vlm server, keyless), so
    # environment.etc is the honest home; revisit if an API key ever appears.
    environment.etc."visionreviewd/config.json".text = builtins.toJSON {
      model = visionreviewdModel;
      baseUrl = "http://127.0.0.1:${toString ports.llama-vlm-e4b}/v1";
      dataDir = "/var/lib/visionreviewd/data";
      reviewsDir = "/var/lib/visionreviewd/reviews";
      interval = "10m";
      timeout = "12m";
      # Health gate OFF (2026-12-11): this host's model endpoint is a
      # socket-activated llama-vlm server, so it is never down, only loading
      # on demand. The gate's GET /v1/models every 10 minutes was the only
      # traffic the cap backend ever saw: each probe is a bridge unit, the
      # idle check counts bridge lines as activity, and the 9 GB model stayed
      # resident from 2026-12-07 21:51 without one inference (status report
      # 2026-12-11 00:42, F7). Without the gate a pass that finds no view
      # opens no connection and the idle TTL unloads the model; a pass with
      # views waits in the socket backlog instead of being skipped.
      healthGate.enabled = false;
      sourceURLs = visionreviewdSites;
      projects = builtins.mapAttrs (site: _: [
        "/home/${config.users.primaryUser}/.local/share/vision-review-agent/screenshots/${site}/*.png"
      ]) visionreviewdSites;
    };

    services = {
      udisks2.enable = true;
      sops-config.enable = true;
      # nextd dispatch queue (hand-placed user daemon): system-side
      # integration only — textfile collector, registry entry, dashboard
      # tile, vHost. Runbook: docs/services/nextd.md
      nextd-monitor.enable = true;
      # CrowdSec engine (agent + LAPI on loopback:8082, metrics :6061).
      # Stage 1: detection only — sshd + Caddy acquis, LAN whitelisted, NO
      # bouncer yet. Runbook: docs/services/crowdsec.md; adoption decision
      # + staged plan: docs/research/2026-10-14_20-25_crowdsec-nixos-study.md
      crowdsec.enable = true;
      caddy.enable = true;
      forgejo.enable = true;
      # G1 window (Samsung-TLC dedicated subvol at /var/lib/forgejo). STAGED
      # flip: deploying this before scripts/migrate-forgejo-subvol.sh
      # `finalize` is SAFE but leaves the forgejo family DOWN (loud, Gatus)
      # — every stateful unit condition-gates on the .subvol-migrated marker
      # finalize writes, so no fresh state can be minted on an empty/stale
      # subvol. Owner window: prepare (live, non-disruptive) → build toplevel
      # → finalize → deploy. Runbook: scripts/migrate-forgejo-subvol.sh header
      # + docs/services/forgejo.md (Storage).
      forgejo.dedicatedSubvolume = true;
      # Commit-signature verification: the forge links a signed commit to a
      # user (and their keys) only when the COMMITTER EMAIL is on the
      # account AND the signing key carries verified=1. The provisioning
      # default (lars@local) matched no real git identity, and
      # admin/API-added keys land verified=0 — together every SSH-signed
      # commit rendered "No known key found for this signature in database"
      # (found 2026-11-11 on webphone-android). Registered here: the global
      # git identity + the GitHub-noreply address SystemNix commits carry,
      # and BOTH signing identities (evo-x2 id_ed25519, the MacBook
      # nix-declared key — it signs SystemNix commits as the noreply
      # identity).
      forgejo.userEmails.lars = [
        "git@lars.software"
        "larsartmann@users.noreply.github.com"
      ];
      forgejo.verifiedSigningKeys.lars = [
        # lars@evo-x2 ~/.ssh/id_ed25519 (forgejo title:
        # lars-evo-x2-id_ed25519) — webphone-android signing identity
        "SHA256:1hFd8eVRpqKqgzmT6ZDG6RxkE9KdPiNabX5yHZPVTMw"
        # lars@Lars-MacBook-Air-2026-04 (forgejo title: nix-declared) —
        # signs SystemNix commits as larsartmann@users.noreply.github.com
        "SHA256:PCt1vyHm3QHeGoRO0rM8UER3gyEXRDOxX4fNuZPNURs"
      ];
      # First PRIMARY repos (owner decisions 2026-10-16): `domains` (GitHub
      # Actions billing-dead since 2026-09-08; CI moves to the native
      # forgejo runner, label `native`; migration queue:
      # ~/projects/domains/TODO_LIST.md) and `eventcatalog-hub` (flipped
      # live 2026-10-16 via forgejo-flip@ — native flag + full import
      # verified, push mirror to GitHub attached 8h + sync_on_commit;
      # local dev origin = forgejo@evo-x2.home.lan, `github` remote =
      # fallback). Everything else stays GitHub-primary. Phase 5 of
      # forgejo-github-sync keeps the push mirrors attached idempotently
      # and refuses any listed repo still marked pull-mirror — flip first
      # (forgejo-flip@<name>), then deploy a change to this list.
      # Runbook: docs/services/forgejo.md (Staged-primary).
      forgejo.canonicalRepos = [
        "domains"
        "eventcatalog-hub"
        # Native-since-inception (2026-10-19): the repo was created PRIVATE on
        # Forgejo via SSH push-to-create (default private) and its GitHub twin
        # was created PRIVATE too; phase 5 attaches the push mirror on the
        # next deploy. No .github/workflows in the repo, so the repo-scoped
        # sync PAT suffices (the `workflow` scope is not needed).
        "company-master-data"
        # Native-since-inception (2026-10-25): created PRIVATE via SSH
        # push-to-create, GitHub twin created PRIVATE and seed-pushed by
        # hand (the seed carried .github/workflows/ci.yml, which the sync
        # PAT cannot push). UNLIKE company-master-data this repo HAS
        # .github/workflows — the sync PAT is missing the `workflow`
        # scope (the live domains freeze, 114 commits behind as of
        # 2026-10-25), so the attached mirror will only flow commits
        # that do not touch workflow files until the PAT is regenerated
        # with repo+workflow and the sops secret redeployed.
        "webphone-android"
        # Flipped 2026-10-25 (forgejo-flip@gogenfilter): import fully
        # verified (11 open PRs, 10 releases, master = GitHub HEAD) but the
        # flip's then-buggy issue-counter verify false-failed AFTER the
        # import and skipped the push-mirror attach — this list entry is
        # what attaches it idempotently via phase 5. HAS .github/workflows
        # until the migration cutover deletes them: mirror pushes that touch
        # workflow files need the sync PAT to carry the `workflow` scope
        # (same regeneration as domains, docs/services/forgejo.md).
        "gogenfilter"
        # Pilot for the Forgejo-primary fleet migration (master plan
        # 2026-10-12): .forgejo/workflows CI/release pushed to GitHub
        # master first (the full-import flip preserves them). Flip with
        # forgejo-flip@dnsblockd, then this entry attaches the push
        # mirror (8h + sync_on_commit) via phase 5. The repo's release
        # workflow calls forgejo-release-shadow, so the GitHub twin
        # keeps receiving release assets for proxy.golang.org.
        "dnsblockd"
        # Native-since-inception (2026-10-28): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via SSH
        # push-to-create, GitHub twin created PRIVATE and seed-pushed by
        # hand. No workflow files in the repo, so the repo-scoped sync PAT
        # suffices (company-master-data precedent). Phase 5 attaches the
        # push mirror on the next deploy.
        "media-atlas"
        # Native-since-inception (2026-10-29): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via SSH
        # push-to-create, GitHub twin created PRIVATE and pushed by hand.
        # No workflow files in the repo, so the repo-scoped sync PAT
        # suffices (media-atlas precedent). Phase 5 attaches the push
        # mirror on the next deploy.
        "pingen-spike"
        # Native-since-inception (2026-11-02): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via SSH
        # push-to-create, GitHub twin created PRIVATE and pushed by hand.
        # No workflow files in the repo, so the repo-scoped sync PAT
        # suffices (pingen-spike precedent). Phase 5 attaches the push
        # mirror on the next deploy. Consumed by the desktop as a HOME
        # module (flake input `quotaboard`, desktop/quickshell.nix).
        "quotaboard"
        # Native-since-inception (2026-11-25): extracted from this repo's
        # pkgs/ai-meter with its history. Created PRIVATE via SSH
        # push-to-create, GitHub twin created PRIVATE and pushed by hand.
        # No .github/workflows in the repo, so the repo-scoped sync PAT
        # suffices (quotaboard precedent). Phase 5 attaches the push mirror
        # on the next deploy. Consumed for its package (flake input
        # `ai-meter`, modules/nixos/services/ai-meter.nix).
        "ai-meter"
        # Native-since-inception (2026-11-04): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via SSH
        # push-to-create, GitHub twin created PRIVATE and pushed by hand.
        # No workflow files in the repo, so the repo-scoped sync PAT
        # suffices (pingen-spike precedent). Phase 5 attaches the push
        # mirror on the next deploy.
        "fine-tune"
        # Native-since-inception (2026-11-04): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via SSH
        # push-to-create, GitHub twin created PRIVATE and pushed by hand.
        # Only .github/dependabot.yml (no workflow files), so the
        # repo-scoped sync PAT suffices (media-atlas precedent). Phase 5
        # attaches the push mirror on the next deploy.
        "pim-sync"
        # Native-since-inception (2026-11-10): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via SSH
        # push-to-create, GitHub twin created PRIVATE and pushed by hand.
        # Only .github/dependabot.yml (no workflow files), so the
        # repo-scoped sync PAT suffices (pim-sync precedent). Push mirror
        # attached by hand at creation (phase-5-identical API call, 8h +
        # sync_on_commit) and verified flowing; phase 5 stays idempotent.
        "business-networking"
        # Native-since-inception (2026-11-14): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via SSH
        # push-to-create, GitHub twin created PRIVATE and pushed by hand.
        # Only .github/dependabot.yml (no workflow files), so the
        # repo-scoped sync PAT suffices (pim-sync precedent). Push mirror
        # NOT hand-attached (admin token root-only in that session);
        # phase 5 attaches it (8h + sync_on_commit) on the next deploy —
        # until then the twins are kept in sync by dual-push only.
        "touchbase"
        # Flipped 2026-11-26 (forgejo-flip@audiblesync; listed here on
        # 2026-11-15, but the flip unit had never run before): the repo
        # migrated OFF GitHub Actions (billing blocked every job from
        # starting — no CI step ever executed there) to Forgejo Actions on
        # this runner.
        # `.forgejo/workflows/ci.yml` (BuildFlow full gate + test-count,
        # runs-on native) was pushed to GitHub master FIRST so the
        # full-import flip preserves it, and `.github/workflows/` was
        # DELETED (dnsblockd pilot pattern) so the sync PAT never hits the
        # missing-`workflow`-scope freeze that stalled domains at 114
        # commits. Local dev origin = forgejo@evo-x2.home.lan (switched in
        # the same command as the flip), `github` remote = fallback mirror
        # target.
        "audiblesync"
        # Native-since-inception (2026-11-20): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via SSH
        # push-to-create, GitHub twin created PRIVATE and pushed by hand.
        # Only .github/dependabot.yml (no workflow files), so the
        # repo-scoped sync PAT suffices (business-networking precedent).
        # Push mirror attached by hand at creation (phase-5-identical API
        # call, 8h + sync_on_commit) and verified flowing; phase 5 stays
        # idempotent.
        "summit-planner"
        # Native-since-inception (2026-11-23): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via SSH
        # push-to-create, GitHub twin created PRIVATE and pushed by hand.
        # No .github at all (config/docs-only RouterOS repo), so the
        # repo-scoped sync PAT suffices (pingen-spike precedent). Push
        # mirror NOT hand-attached (owner chose deploy-now over a hand
        # attach); phase 5 attaches it (8h + sync_on_commit) on the
        # next deploy — until then the twins are kept in sync by dual-push
        # (touchbase precedent).
        "networking"
        # Native-since-inception (2026-11-26): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PUBLIC on
        # Forgejo via the API (push-to-create defaults private), GitHub
        # twin created PUBLIC and pushed by hand. Only .github/dependabot.yml
        # (the workflows dir is empty), so the repo-scoped sync PAT
        # suffices (pim-sync precedent). Push mirror attached by hand at
        # creation (phase-5-identical API call, 8h + sync_on_commit) and
        # verified flowing; phase 5 stays idempotent.
        "modloc"
        # Native-since-inception (2026-11-26): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via the
        # API, GitHub twin created PRIVATE and pushed by hand. No workflow
        # files in the repo, so the repo-scoped sync PAT suffices
        # (summit-planner precedent). Push mirror attached by hand at
        # creation (phase-5-identical API call, 8h + sync_on_commit) and
        # verified flowing; phase 5 stays idempotent.
        "buy-list"
        # Native-since-inception (2026-11-26): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via the
        # API, GitHub twin created PRIVATE and pushed by hand. No workflow
        # files in the repo, so the repo-scoped sync PAT suffices
        # (summit-planner precedent). Push mirror attached by hand at
        # creation (phase-5-identical API call, 8h + sync_on_commit) and
        # verified flowing; phase 5 stays idempotent.
        "cra-business-website"
        # Native-since-inception (2026-11-26): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PUBLIC on
        # Forgejo via the API (push-to-create defaults private), GitHub
        # twin created PUBLIC and pushed by hand. No workflow files in the
        # repo, so the repo-scoped sync PAT suffices (summit-planner
        # precedent). Push mirror attached by hand at creation
        # (phase-5-identical API call, 8h + sync_on_commit) and verified
        # flowing; phase 5 stays idempotent.
        "ERP-Command-Event-Query-Flow-Graph"
        # Native-since-inception (2026-12-01): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via SSH
        # push-to-create, GitHub twin created PRIVATE and pushed by hand.
        # Only .github/dependabot.yml (no workflow files), so the
        # repo-scoped sync PAT suffices (pim-sync precedent). Push mirror
        # NOT hand-attached; phase 5 attaches it (8h + sync_on_commit) on
        # the next deploy — until then the twins are kept in sync by
        # dual-push (touchbase precedent).
        "lead-engine"
        # Native-since-inception (2026-12-10): created PRIVATE via SSH
        # push-to-create, GitHub twin created PRIVATE and pushed by hand.
        # No .github/ directory, so the repo-scoped sync PAT suffices.
        # Push mirror NOT hand-attached; phase 5 attaches it (8h +
        # sync_on_commit) on the next deploy — until then the twins are
        # kept in sync by dual-push (lead-engine precedent).
        "rack-twin"
        # Flipped 2026-12-15 (forgejo-flip@nextd): was a GitHub pull mirror
        # created 2026-11-18 as the Forgejo-CI activation precondition and
        # lagging master. Native now with full import verified (master =
        # GitHub HEAD, PRs carried); the flip attached the push mirror and
        # the next push flowed to GitHub within seconds (sync_on_commit).
        # HAS .github/workflows/ci.yml (billing-dead, kept for history +
        # Dependabot per nextd AGENTS.md) AND .forgejo/workflows/ci.yml
        # (the live gate): mirror pushes touching .github/workflows need
        # the sync PAT workflow scope (gogenfilter precedent). Local dev
        # origin = forgejo@forgejo.home.lan, `github` remote = fallback
        # mirror target (audiblesync pattern).
        "nextd"
        # Native-since-inception (2026-12-19): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via
        # SSH push-to-create, GitHub twin created PRIVATE and pushed by
        # hand. HAS .forgejo/workflows/ci.yml (the live gate, native
        # runner) and NO .github/workflows, so the repo-scoped sync PAT
        # suffices (company-master-data precedent). Local dev origin =
        # forgejo@evo-x2.home.lan, `github` remote = the twin. Phase 5
        # attaches the push mirror on the next deploy.
        "paperless-facts"
        # Native-since-inception (2026-12-21): the screenshot collector
        # extracted from monitor365 into a collector-utils family sibling
        # (path dependency `../collector-utils`, resolved locally through
        # [patch.crates-io]; monitor365 pins it as a flake input). Created
        # PRIVATE via SSH push-to-create, GitHub twin created PRIVATE and
        # pushed by hand, tag v0.1.0 on both. HAS .github/workflows/ci.yml
        # (the family's documented gate matrix; billing-dead) and
        # .github/dependabot.yml, so the attached mirror only flows
        # commits that do not touch workflow files until the sync PAT
        # carries the `workflow` scope (webphone-android precedent). Local
        # dev origin = forgejo@forgejo.home.lan, `github` remote = the
        # twin. Phase 5 attaches the push mirror on the next deploy;
        # until then both remotes are pushed by hand.
        "screenshot-monitor"
        # Native-since-inception (2026-12-22): the repo was local-only
        # before (auto-commit daemon, no remotes). Created PRIVATE via
        # SSH push-to-create, GitHub twin created PRIVATE and pushed by
        # hand. HAS .github/workflows/ci.yml (billing-dead), so the
        # attached mirror only flows commits that do not touch workflow
        # files until the sync PAT carries the `workflow` scope
        # (webphone-android precedent). Local dev origin =
        # forgejo@evo-x2.home.lan, `github` remote = the twin. Phase 5
        # attaches the push mirror on the next deploy; until then both
        # remotes are pushed by hand.
        "SIB"
        # Native-since-inception (2026-12-22): the tracker service of the
        # honest e-mail tracking plan in nix-email (the wrapper module and
        # the pinned package expression stay there). Scaffolded from
        # go-service-template. Created PRIVATE via SSH push-to-create,
        # GitHub twin created PRIVATE and pushed by hand. HAS
        # .forgejo/workflows/ci.yml (the live gate, native runner) and NO
        # .github/workflows, so the repo-scoped sync PAT suffices
        # (paperless-facts precedent). Local dev origin =
        # forgejo@evo-x2.home.lan, `github` remote = the twin. The
        # forgejo-github-sync discovery attached the push mirror at
        # creation (20:54 the same day, 8h + sync_on_commit); phase 5
        # stays idempotent.
        "mail-facts"
        # Native-since-inception (2027-01-02): the fleet minimum package
        # set (github:LarsArtmann/nix-base). Created on Forgejo via
        # push-to-create then set PUBLIC via the API; GitHub twin created
        # PUBLIC and pushed by hand. `.forgejo/workflows/check.yml` is the
        # CI (native runner), no .github/workflows, so the repo-scoped sync
        # PAT suffices. Phase 5 attaches the push mirror on the next deploy.
        "nix-base"
      ];
      immich = {
        enable = true;

        # Takeout migration key (2026-11-13). Google Photos -> Immich
        # (immich-go 0.32.0, scripts/takeout-ingest-photos.sh) needs a scoped
        # key — NOT a key file dropped into the archive staging dir on the
        # pool. The root converger `immich-api-key-provision` inserts it
        # directly into Immich's api_key table (peer-auth postgres; Immich is
        # OIDC-only, so no API bootstrap exists) and renders the 0400 env file
        # the script reads. Scope = immich-go's documented permission set
        # (docs/installation.md "API Permissions") MINUS asset.delete: an
        # archive import must never carry a delete capability. Rotation:
        # rm /var/lib/immich-api-keys/takeout-import.env + restart
        # immich-api-key-provision (runbook: docs/services/immich.md).
        apiKeys.takeout-import = {
          permissions = [
            "album.create"
            "album.read"
            "albumAsset.create"
            "asset.copy"
            "asset.download"
            "asset.read"
            "asset.statistics"
            "asset.update"
            "asset.upload"
            "job.create"
            "job.read"
            "server.about"
            "stack.create"
            "tag.asset"
            "tag.create"
            "user.read"
          ];
          owner = "lars";
          group = "users";
          url = "http://127.0.0.1:${toString ports.immich}";
        };
      };
      # MediaAtlas federation hub GROUNDWORK (v0.1 plan L11 + L03 enabler,
      # repo ~/projects/media-atlas): read-only media_atlas PG role on the
      # immich DB (smart_search) + Immich external-library read access to
      # the DiscordSync archive (ADR-061 runbook). hub.enable adds the L25
      # serve unit: atlas serve on loopback 8493 behind map.home.lan (plain
      # layer — the hub's own session login is the one auth gate); the shared
      # immich-api-key-provision converger mints the outbound Immich key
      # (tag.read + library.read included). Deploy = owner action in an
      # IO-quiet window: past media-atlas 19141c5 it flips the hub to the
      # session login, so register the passkey right after the switch. The
      # journal seed (the repo's docs/deploy/flip-card.md) is done since
      # gen 979.
      # Runbook: docs/services/media-atlas.md
      media-atlas = {
        enable = true;
        immichExternalLibrary.enable = true;
        hub.enable = true;
        # The CLIP model Immich actually embeds with (verified via
        # GET /api/system-config 2026-10-29); text queries must embed in
        # the same space or search ranks garbage.
        hub.immich.mlModel = "ViT-B-32__openai";
        # Nightly refresh (v0.1 plan L17.5/L25.1): embeddings diff poll at
        # 02:00 + UMAP refit at 03:00 (umap wants+after the poll, so a
        # missed poll re-runs before the fit) + NSFW verdict lane join at
        # 04:00 (order-only after the refit, own failure domain). All
        # idempotent; the join landed once the hub's merge-fold contract
        # was pinned upstream (go-codec v0.3.3 + TestJoinLanes pin).
        hub.pollEmbeddings.enable = true;
        hub.umapNightly.enable = true;
        hub.laneJoin.enable = true;
        # Nightly journal dump to the pool (05:00, online sqlite .backup,
        # 14d retention, restic-app-dumps pickup at 05:45) — C10.3.
        hub.dbBackup.enable = true;
      };
      # OpenCloud pilot (cloud.home.lan, LAN/VPN-only, complement mode —
      # Google Drive stays canonical). Production line 7.2.4, posix driver,
      # Pocket ID external OIDC with declarative role mapping via the
      # opencloudAdmin/opencloudUser groups. Plan:
      # docs/planning/2026-10-25_13-30_SUPERB-opencloud-pilot-adoption.md
      # Runbook: docs/services/opencloud.md
      opencloud.enable = true;
      paperless.enable = true;
      # Wave-6 remediation flag DROPPED 2026-10-20: the owner restored the DB
      # manually at 2026-10-19 07:31 (pg_restore from the 02:01 dump); the
      # schema-guarded oneshot verified "schema present, nothing to restore"
      # on its first and only activation. The option + unit stay in
      # paperless.nix (off by default) for future incidents.
      # Declarative dashboards: saved views provisioned via the REST API
      # (create-only; defaults = Gmail Archive + Encrypted views). Owner
      # auto-resolves to the Pocket ID SSO user (fallback admin). Runbook:
      # docs/services/paperless.md (Dashboards section).
      paperless-dashboard.enable = true;
      # Declarative metadata vocabulary (audit 2026-10-29). paperless-gpt can
      # only classify into an EXISTING document type, and the archive shipped
      # with three (Bill / Bank Receipt / Bank Statement) against 1,781
      # untyped documents, so the extraction prompt had almost nothing to
      # choose from. Create-only, additive, safe to extend.
      paperless-dashboard.ensureDocumentTypes = [
        "Invoice"
        "Receipt"
        "Contract"
        "Letter"
        "Tax Document"
        "Insurance"
        "Payslip"
        "Identity Document"
      ];
      # `empty-content` marks documents whose OCR produced nothing (382 of
      # 1,793 on 2026-10-29: signed bank PDFs, password-protected statements,
      # text-free photos). Tagging the gap makes it visible and auditable
      # instead of silently unsearchable.
      paperless-dashboard.ensureTags = [ "empty-content" ];
      # Machine and lifecycle tags must never auto-match: matching_algorithm
      # AUTO (6) feeds paperless's hourly classifier, and an AUTO INBOX tag
      # makes it train on every arriving document (the 2026-09-06
      # empty-vocabulary incident). Enforced on every provisioner run.
      paperless-dashboard.enforceTagMatchingNone = [
        "new"
        "gmail"
        "sweaty"
        "ai-generated"
        "Accounting"
        "empty-content"
        "encrypted"
        "needs-review"
      ];
      paperless-dashboard.savedViews = [
        {
          name = "No text (needs attention)";
          icon = "exclamation-triangle";
          filterRules = [
            {
              ruleType = 6;
              tagName = "empty-content";
            }
          ];
        }
        {
          # bank-sync receipts plan T22 (2026-12-19): the archive documents
          # that carry bank-sync's receipt key but address no Wise transfer.
          # Rule 42 is Paperless's custom-field query (documents/models.py,
          # RULE_TYPES); it resolves the field by NAME, so no field id is
          # pinned. Live on 2026-12-19: 987 documents (1433 with the key,
          # 446 keyed wise/receipt/<transfer id>).
          name = "Receipts without transaction";
          icon = "receipt";
          filterRules = [
            {
              ruleType = 42;
              value = ''["AND",[["bank_sync_receipt","exists",true],["NOT",["bank_sync_receipt","istartswith","wise/receipt/"]]]]'';
            }
          ];
        }
      ];
      # Native "Apply AI suggestions" workflow (2026-12-30), created
      # DISABLED: the runbook's gate A4 (a green stage-0 eval of the
      # suggestion quality on the live archive,
      # scripts/paperless-ai-stage0-eval.sh) has not been run, and the
      # go-live is one switch in the UI (docs/services/paperless.md, "The
      # Apply AI suggestions workflow"). Two actions because the switches
      # are per action: title + tags create the tags they name and
      # overwrite the file-name title; the correspondent is matched against
      # existing correspondents only, never created (a wrongly created one
      # would stay in the vocabulary for the classifier).
      paperless-dashboard.workflows = [
        {
          name = "AI suggestions";
          enabled = false;
          triggers = [ "document-added" ];
          actions = [
            {
              fields = [
                "title"
                "tags"
              ];
              createMissing = true;
              overwriteExisting = true;
            }
            {
              fields = [ "correspondent" ];
              createMissing = false;
              overwriteExisting = false;
            }
          ];
        }
      ];
      # paperless-gpt — AI enrichment bridge (custom-field extraction +
      # tag-gated background processing) on llama-chat by default (the NPU
      # FastFlowLM route hangs and core-dumps above ~1k prompt tokens, audit
      # 2026-10-29; see the module's llmUpstream option). Loopback-only
      # (:8106, no auth in the embedded UI), token runtime-minted.
      # AI-max plan A8 (2026-10-02); fields/extraction wiring = A9.
      # AUTO-FOLLOW (owner directive 2026-11-10, supersedes the manual
      # re-enable flip): enable tracks the EFFECTIVE llmUpstream —
      # llama-chat (default, the only viable extraction upstream: FastFlowLM
      # hangs + SIGABRTs above ~1k prompt tokens, live-proven 2026-10-29),
      # fastflowlm only once llmUpstream is re-pointed AND its heap bug is
      # fixed. History: DISABLED 2026-11-03 with llama-chat — extraction
      # needs the always-on 32k-context server the freeze #41-#44 chain
      # retired (owner ruling: crashes stop). Documents queue un-enriched
      # while off; paperless itself and the triage gate (ai-meter-backed)
      # are unaffected. The freeze-41 item-30 on-demand-activation design
      # remains the precondition for llama-chat's OWN return — never
      # against an always-on cold-loading llama-chat.
      paperless-gpt.enable =
        if (config.services.paperless-gpt.llmUpstream or "llama-chat") == "llama-chat" then
          config.services.llama-chat.enable or false
        else
          config.services.fastflowlm.enable or false;
      # paperless-triage — confidence gate IN FRONT of paperless-gpt
      # (decision-triage productionization P1, 2026-10-27): local
      # llama-chat margin verdicts admit documents to the auto tag;
      # below-threshold docs route to needs-review; verdict-down writes
      # NOTHING (the 2026-10-19 burn class). Runbook: docs/services/paperless.md
      # triage section.
      paperless-triage.enable = true;
      # Admission band re-calibrated 2026-10-29 (live audit): the default 30%
      # band on `IO PSI some avg10` is UNREACHABLE on this host, which idles
      # at 40-60% and peaks at 90%+ during ordinary engineering activity
      # (buildflow/gopls/golangci runs). Result was a permanent off-switch:
      # the unit logged 7 completed sweeps in its lifetime and REFUSED every
      # other run, so paperless-gpt received nothing. The gate still exists
      # for heavy disk work (migrate-* scripts, builds); this sweep is a
      # bounded API+GPU job (max 5 verdicts, 4000 content chars, ~1s wall),
      # so 75% keeps a real storm out while letting normal days through.
      paperless-triage.psiMaxPercent = 75;
      # paperless-facts: the invoice and receipt fact service over the
      # Paperless corpus. A loopback HTTP API behind the protected vHost
      # paperless-facts.<domain>, an hourly snapshot and sweep on a
      # timer, and a Paperless API token minted at run time (zero sops).
      # The roster is the company master data checkout, bound read-only
      # into the sync unit. Runbook: docs/services/paperless-facts.md.
      paperless-facts.enable = true;
      # touchbase: the outbound touchpoint daemon, in a DRY RUN (it plans
      # and gates; no research, no draft, no upload) until the owner fills
      # the five keys of the sops file and sets dryRun = false. Its AI calls
      # ride ai-meter, as the client its module declares; the nightly copy
      # of its event store goes onto the pool. Runbook: docs/services/touchbase.md.
      touchbase = {
        enable = true;
        backup.enable = true;
      };
      # ai-meter — transparent metering proxy for every OpenAI-compatible
      # AI call (tokens, cost, latency, per-client attribution → SigNoz +
      # /var/lib/ai-meter/usage.jsonl). Clients: crush (crushrc extraRc),
      # paperless-gpt (→ fastflowlm upstream), inboxclean (→ llama-chat
      # upstream), browser-history (→ llama-chat upstream; root-owned key —
      # DynamicUser server, systemd reads the env file as root),
      # cv-coaching/cv-tailor (→ synthetic upstream).
      # Runbook: docs/services/ai-meter.md.
      ai-meter.enable = true;
      # The local-first facts the dashboard needs: which upstreams never
      # leave the host, which one serves only embeddings, and what the
      # local brain would cost at its closest hosted reference. The
      # counterfactual row is a WORKING assumption (2026-12-16): the
      # uncensored Qwen4 fine-tune has no published hosted price, so it
      # uses the closest hosted 35B-A3B reference from ai-meter's module
      # example (0.6/2.2/0.3) until the owner names the real twin. It is
      # not a spend row and never changes a call's cost.
      ai-meter.localUpstreams = [ "llama-chat" ];
      ai-meter.embeddingUpstreams = [ "llama-embeddings" ];
      ai-meter.counterfactualCosts."qwen4-35b-a3b-uncensored" = {
        input = 0.6;
        output = 2.2;
        cachedInput = 0.3;
      };
      # model_state.path sits ON the base_url, which already ends in /v1:
      # the empty default would poll /v1/v1/models and 404 forever.
      ai-meter.modelState."llama-chat".path = "/models";
      # The proxy's door for clients on other LAN hosts: HTTPS through Caddy
      # (ai-meter-api.home.lan), LAN-only. The proxy's own listener stays on
      # loopback. Live with the deploy that carries this line.
      ai-meter.lanApi.enable = true;
      ai-meter.clients = {
        # crush interactive + daemon sessions read the raw key at
        # session start (crushrc extraRc in home.nix).
        crush.user = config.users.primaryUser;
        # broadwell, the laptop: owner ruling 2026-12-12, it holds no raw
        # provider key, every AI call it makes goes through this proxy. A
        # person is waiting there, so interactive. Its key is a sops file
        # that the laptop renders too (docs/services/ai-meter.md,
        # "Clients on other hosts").
        crush-broadwell = {
          priority = "interactive";
          persistentKey = {
            sopsFile = ../../../platforms/nixos/secrets/ai-meter-broadwell.yaml;
            key = "client_key";
          };
        };
      }
      // lib.optionalAttrs config.services.paperless-gpt.enable {
        paperless-gpt = {
          user = "paperless-gpt";
          envKey = "OPENAI_API_KEY";
        };
      }
      // lib.optionalAttrs config.services.paperless-triage.enable {
        # Verdict calls ride the llama-chat upstream through the proxy
        # (owner single-endpoint direction, 2026-10-27).
        paperless-triage = {
          user = "paperless-triage";
          envKey = "OPENAI_API_KEY";
        };
      }
      // lib.optionalAttrs config.services.paperless.enable {
        # LLM-index embedding calls ride the llama-embeddings upstream
        # through the proxy (same single-endpoint direction; envKey is the
        # paperless env var the runtime mint must override).
        paperless = {
          user = "paperless";
          envKey = "PAPERLESS_AI_LLM_EMBEDDING_API_KEY";
        };
        # Native AI suggestions (title/tags/correspondent, the "Apply AI
        # suggestions" workflow) ride the llama-chat upstream through the
        # proxy: one key per consumer env var (2026-12-30).
        paperless-ai = {
          user = "paperless";
          envKey = "PAPERLESS_AI_LLM_API_KEY";
        };
      }
      // lib.optionalAttrs (config.services.inboxclean.enable or false) {
        inboxclean = {
          user = "inboxclean";
          envKey = "OPENAI_API_KEY";
        };
      }
      // lib.optionalAttrs config.services.browser-history.enable {
        # DynamicUser server: no stable uid can own the key — the mint's
        # chown-to-root path is the designed shape, and systemd reads the
        # EnvironmentFile as root at unit start. Interactive AI (summaries
        # + /chat) → llama-chat upstream: always-on CPU, immune to the flm
        # memory-guard sacrifice/cap windows that made the old direct-flm
        # wiring never work from the UI (2026-10-27).
        browser-history = {
          user = "root";
          envKey = "LLM_API_KEY";
        };
      }
      // lib.optionalAttrs config.services.cv-server.enable {
        # CV funnel LLM surfaces ride the synthetic upstream through the
        # proxy (2026-11-11 owner decision: Synthetic is the outbound-
        # drafting provider). Two clients = separate token/cost
        # attribution for coaching (letters + reply refinement + alert
        # refiner) vs tailor (JD tailoring); the minted env files carry
        # the exact CV_* override vars the pull-model env bridge reads.
        # Chat stays on its direct-synthetic sops key (2026-11-02
        # wiring) — migrating it here is the queued follow-up.
        cv-coaching = {
          user = "cv";
          envKey = "CV_COACHING_API_KEY";
        };
        cv-tailor = {
          user = "cv";
          envKey = "CV_TAILOR_API_KEY";
        };
        # cvagent scan AI extraction (→ zai coding upstream, 2026-11-17):
        # the 05:53 run's sampled per-repo GLM calls meter under their own
        # client name; the minted env file carries OPENAI_API_KEY, the same
        # var the direct-sops wiring used, so the unit's EnvironmentFile
        # just repoints at /run/ai-meter-keys/cvagent.env. Runs as the
        # primary user (the scan unit writes the CV checkout under /home).
        cvagent = {
          user = config.users.primaryUser;
          envKey = "OPENAI_API_KEY";
        };
      };
      # Miniflux RSS reader (rss.home.lan). Admin password rides sops
      # platforms/nixos/secrets/miniflux.yaml — retrieve with the Sops + Age
      # one-liner (break-glass only); daily login is Pocket ID OIDC. The
      # account link (users.openid_connect_id) is provisioned declaratively
      # by miniflux-oidc-setup — WITHOUT it the first SSO login 400s "This
      # user already exists." (callback never links by username).
      # Runbook: docs/services/miniflux.md
      miniflux.enable = true;
      miniflux.oidcLink.enable = true;
      # Grimmory ebook library for Kanyu; runbook: docs/services/grimmory.md
      grimmory.enable = true;
      # stargazer-log: the GitHub stars log of the fleet's public
      # repositories at stargazer-log.<domain>. It sweeps the GitHub API with
      # the token of the sops file stargazer-log.yaml — a PLACEHOLDER until
      # the owner mints the PAT, and until then every sweep fails and the
      # census check is red by design.
      # Runbook: docs/services/stargazer-log.md.
      stargazer-log.enable = true;
      # gmbhg: the HGB annual-statements engine at gmbhg.<domain>, the
      # truth of the holding's company register (one SQLite store, backed
      # up nightly to the pool). Its signing key is the sops file
      # gmbhg.yaml; the first account is registered in the page.
      # Runbook: docs/services/gmbhg.md.
      gmbhg.enable = true;
      # contract-automation (GBCA): the intercompany contract calculator,
      # validator and document renderer behind contracts.<domain>, kept to
      # loopback by the firewall because its binary binds every interface.
      # No state, no secret. Runbook: docs/services/contract-automation.md.
      contract-automation.enable = true;
      # legal-graph: the search API and graph page over the owner's
      # legal-cases checkout at legal-graph.<domain>; the corpus is bound
      # read-only, the index is rebuilt at every start, nothing is written.
      # Runbook: docs/services/legal-graph.md.
      legal-graph.enable = true;
      # ksef-sandbox: the stand-in for Poland's KSeF on loopback, for the
      # invoice tools of this host. Its binary binds every interface and is
      # kept to loopback by the unit's address filter. No page, no vHost.
      # Runbook: docs/services/ksef-sandbox.md.
      ksef-sandbox.enable = true;
      # project-dependency-graph: the dependency graph webUI of the Go
      # projects (`depgraph serve`) at depgraph.<domain>, discovered through
      # project-discovery-daemon and kept to loopback by the unit's address
      # filter. It reads the checkouts and writes nothing.
      # Runbook: docs/services/project-dependency-graph.md.
      project-dependency-graph.enable = true;
      # Explicit, not auto: auto mode requires exactly ONE Pocket ID user and
      # one miniflux user; prod Pocket ID's user count is not guaranteed to
      # stay 1. 'lars' matches both the Pocket ID username and the break-glass
      # miniflux admin (email-prefix fallback: LIKE 'lars@%').
      miniflux.oidcLink.username = "lars";
      # Feeds owned by Nix (additive: feeds added in the UI are never removed).
      miniflux.feedsUser = "lars";
      miniflux.feeds = [
        {
          url = "https://www.internationalcyberdigest.com/rss/";
          title = "International Cyber Digest";
        }
        {
          url = "https://podcast.darknetdiaries.com/";
          title = "Darknet Diaries";
        }
        {
          url = "https://larsartmann.com/rss.xml";
          title = "Lars Artmann — Blog, Case Studies & Talks";
        }
      ];
      # nsfw-classifier (Go/ONNX NSFW image server on nsfw.home.lan:8104).
      # Backend for the browser extension helium auto-loads
      # (--load-extension in platforms/common/packages/base.nix): with
      # default settings the extension auto-discovers this server and pairs
      # via its /readyz token — zero user engagement. Fast mode (single
      # falconsai model); models read from the live checkout. Details:
      # modules/nixos/services/nsfw-classifier.nix header.
      #     nsfw-classifier.enable = true;
      # Central outbound mail relay (Postfix null client on 127.0.0.1:25 →
      # authenticated Resend submission). Ships with a PLACEHOLDER sops
      # credential: every send defers in the postfix queue until the real
      # API key is set (go-live runbook: docs/services/mail-relay.md).
      # Consumers wired to it: paperless (outbound), forgejo (notifications),
      # system/cron mail (root/postmaster aliases).
      mail-relay.enable = true;
      # The weekly canary (2026-12-26): the bounce rule pages only when
      # something is sent, and the CV pipeline is the relay's only organic
      # sender today, so the canary goes out under that sender's identity
      # (cv.nix, from = applications@artmann.tech): a from-domain the
      # provider stops verifying fails the canary exactly as it fails the
      # pipeline (artmann.tech unverified at Resend from about 2026-11-16,
      # every application bounced).
      mail-relay.canary = {
        enable = true;
        fromAddress = "applications@artmann.tech";
      };
      # DMARC/TLS-RPT aggregate-report collection (parsedmarc) polling the
      # dmarc@larsartmann.cloud mailbox on the Stalwart server (pbx-artmann
      # VPS, upstream github:LarsArtmann/nix-email). larsartmann.cloud is the
      # DMARC collector domain (owner decision 2026-09-30): it is the only
      # domain whose MX points at our server (artmann.tech is Google
      # Workspace — a dmarc@artmann.tech mailbox would land at Google and
      # parsedmarc would poll an empty inbox forever); every domain's _dmarc
      # rua points at dmarc@larsartmann.cloud (domains repo, 2026-09-30
      # rollout). Wrapper module: modules/nixos/services/nix-email.nix
      # pre-wires sops (nix-email.yaml), onFailure, the monitored unit +
      # reports-freshness backup row.
      # enable = false PERMANENT (superseded 2026-10-16, runbook §7):
      # Stalwart 0.16 intercepts/parses/stores DMARC aggregates natively
      # (ReportSettings singleton; webadmin /manage/reports/dmarc is the
      # UI) — a flipped parsedmarc would poll an inbox whose reports are
      # consumed at RCPT time, with the placeholder IMAP password still in
      # sops (failed-unit exit-4 class). Never flip on evo-x2.
      dmarc-monitor = {
        enable = false;
        settings.imap = {
          host = "mail.artmann.tech";
          port = 993;
          ssl = true;
          # Stalwart GOTCHA (upstream README): IMAP LOGIN resolves by the
          # principal NAME — the account must be created with its address
          # as the principal name.
          user = "dmarc@larsartmann.cloud";
        };
      };
      # Google Drive → HDD pool mirror (rclone) + Drive → Paperless ingest
      # (the 2026-10-19 Drive-to-paperless migration). DORMANT until the
      # OAuth go-live checklist completes (docs/services/google-sync.md):
      # (1) Google Cloud OAuth client with Drive API, publishing status
      # "In production" (testing-mode tokens die after 7 days), (2)
      # `rclone authorize "drive"` per account (gdrive, gdrive-shared,
      # gwork), (3) fill the sops rclone.conf scaffold
      # (platforms/nixos/secrets/google-sync.yaml), (4) flip
      # google-sync.enable below + deploy — drive-paperless rides the SAME
      # flip (its sources default 1:1 from google-sync.mirrors), (5) verify
      # the ~1.9 TB seed + first ingest run. Fill tokens BEFORE flipping:
      # the config-check ExecStartPre fails fast with the checklist pointer
      # while placeholders remain.
      google-sync.enable = false;
      drive-paperless.enable = config.services.google-sync.enable;
      # Audible library → HDD pool archive (audible-cli, weekly full-library
      # download of every book in the Audible account + DRM-free M4B
      # conversion). LIVE 2026-11-10: owner ran `audible-quickstart`; the
      # two device credentials landed in
      # platforms/nixos/secrets/audible-sync.yaml (agent-side sops ingest
      # via runtime-variable expansion, minimal {"adp_token",
      # "device_private_key"} shape). First seed downloads the WHOLE
      # library (48h timeout); weekly runs converge in minutes. The unit's
      # config-check ExecStartPre keeps failing loudly if the credential
      # shape regresses.
      audible-sync.enable = true;
      # audiblesync — the AudibleSync WebUI (audiblesync.home.lan,
      # protected layer): event-sourced tracker over the SAME pool tree +
      # audible-cli auth as the archive oneshot above (shared
      # `audible-sync` identity — the module asserts co-enable). Its
      # "Sync now" runs one ASIN through the proven AAX pipeline; the
      # library state lives in a small SQLite DB backed up nightly to
      # /mnt/pool/backups/audiblesync. LIVE with the 2026-11-14 deploy.
      audiblesync.enable = true;
      # pim-sync — Google People ↔ Stalwart CardDAV contacts sync (oneshot
      # + 5min jittered timer; Stalwart single truth, Google a sync edge).
      # ENABLED 2026-11-27, GO LIVE 2026-12-15 (both Google gates closed:
      # app published + four grants renewed; runbook has the sequence).
      # DONE agent-side: the Stalwart DAV account + app password on
      # mail.artmann.tech (2026-11-18) and the dashboard bearer token
      # (2026-11-27).
      # enable = true is SAFE while those keys are still PLACEHOLDER
      # because the wrapper adds an ExecCondition secret gate: the unit is
      # SKIPPED (inactive, no failure, no OnFailure) until every material
      # is real, so the 5min timer cannot become an alert storm or trip the
      # failed-unit exit-4 deploy trap (dmarc-monitor class). GO LIVE
      # 2026-12-15: grants renewed through the automated consent flow, the
      # full-sync 400 root-caused upstream (requestSyncToken must repeat
      # on every listing page; pim-sync 310fdd3) and the lock floated.
      # Runbook: docs/services/pim-sync.md.
      # Wrapper: modules/nixos/services/pim-sync.nix pre-wires the package
      # pin, gate, onFailure, registry + catalog entries. Plan:
      # docs/planning/2026-11-04_19-35_pim-sync-systemnix-integration-wave.md
      pim-sync.enable = true;
      pim-sync.live = true;
      # Per-leg change cap for live runs (the guard refuses an uncapped
      # --live, ErrNoCap). 1000 sits above the first full-sync projection
      # (546 personal contacts; work similar) so the first live run can
      # build both books; tighten once the steady state is incremental.
      pim-sync.maxChanges = 1000;
      # DAV host, pinned rather than inherited (2026-12-07): the
      # upstream default named the telephony vhost (pbx.artmann.tech)
      # until pim-sync 429367a, which answers every PROPFIND with 403
      # (CSRF rejection; 921 failed runs). The sync's Stalwart account
      # lives on the mail vhost.
      pim-sync.davUrl = "https://mail.artmann.tech";
      # Leg metrics (2026-12-07): upstream's option defaults to off,
      # and with it off the dashboard at pimsync.<domain> reports
      # "nothing observed yet" however the timer runs. The wrapper's
      # ExecStopPost publisher copies each snapshot on for Prometheus.
      pim-sync.metricsFile = "/var/lib/pim-sync/metrics.prom";
      # Dashboard fleet rows (2026-11-19 plan B3; owner ruling 2026-11-18
      # fleet-ON): loopback bind + sops-owned bearer token. 2026-12-03: the
      # bind moved from the NetBird IP to loopback because the dashboard is
      # served at https://pimsync.<domain> (services.integration.pim-sync in
      # the wrapper) and Caddy proxies localhost:<port>; the token stays,
      # it is the dashboard's own login. Port is pim-sync-ui (8111), NOT the
      # upstream default 8099 — inboxclean owns 127.0.0.1:8099 on this host
      # (lib/ports.nix).
      # Token-rotation ruling (2026-11-19): rotation = restart-on-sops-
      # redeploy; sops.nix restartUnits bounces pim-sync-ui.service, which
      # re-reads the file at boot — no SIGHUP/hot-reload build.
      pim-sync.dashboard = {
        addr = "127.0.0.1:${toString ports.pim-sync-ui}";
        authTokenFile = "/run/secrets/pim-sync/ui-token";
      };
      # Per-project crush session DBs → Samsung TLC (/mnt/hot). Structural
      # fix for the 2026-09-14 QLC-root IO storm (guard Zone 6 cycling flm,
      # DEPLOY_FORCE_PRESSURE escapes): crush-hot-db-migrate moves each
      # ~/projects/*/.crush dir to /mnt/hot/crush and leaves a symlink;
      # runs from a daily timer + deploy.sh provisioner loop, skips live
      # sessions. See modules/nixos/services/crush-hot-db.nix.
      crush-hot-db.enable = true;
      # Samsung hot-DB tier (Phase 2): mounts per-service subvolumes AT the
      # service dataDirs. Entries are added ONE PER WAVE — an entry deployed
      # before its `migrate-hot-db.sh prepare/cutover` mounts an EMPTY subvol
      # over the live dataDir (shadow-split). The full per-wave runbook with
      # the verified entry snippets: docs/services/hot-db.md (waves: gatus →
      # dnsblockd → pocket-id → browser-history → discordsync).
      hot-db = {
        enable = true;
        # Wave 5 (2026-10-12, owner-driven window): DiscordSync event store →
        # Samsung TLC. Unit list per docs/services/hot-db.md (db-heal gets
        # the clean condition-skip instead of a 226 on a detached Samsung).
        # Stance: discordsync carries NO *Directory= implicit RequiresMountsFor
        # (rendered-config sweep, hot-db.md pre-cutover table) — a detached
        # Samsung degrades it gracefully, no caddy treatment needed.
        entries.discordsync = {
          path = "/var/lib/discordsync";
          cow = true;
          unit = "discordsync.service";
          extraUnits = [ "discordsync-db-heal.service" ];
        };
        # Waves 1+4 (2026-10-14, owner-directed combined window): gatus +
        # browser-history → Samsung TLC. Both prepared AND cut over BEFORE
        # this entry landed, so the empty-subvol shadow-split landmine
        # (see above) cannot spring: the subvols were populated and
        # verified before any tree carrying them could deploy. Stance:
        # BOTH carry *Directory= settings (gatus: StateDirectory +
        # RuntimeDirectory; browser-history: StateDirectory +
        # WorkingDirectory — hot-db.md pre-cutover table) → the implicit
        # RequiresMountsFor hard-requires the mounts; kept (not the caddy
        # treatment) because fail-closed is CORRECT for DATABASE stores
        # (never write the QLC shadow dir through the mount).
        entries.gatus = {
          path = "/var/lib/private/gatus";
          cow = true;
          unit = "gatus.service";
        };
        entries.browser-history = {
          path = "/var/lib/private/browser-history";
          cow = true;
          unit = "browser-history.service";
          # token-provision writes the DB; the backup reads it directly. The
          # agent-metrics collector is deliberately NOT wired (ConditionPathIsMountPoint
          # on the shared system-health collector would dark the whole fleet's
          # metrics on a detached Samsung; the dedicated agent-metrics collector
          # fails closed via its own scrape_errors instead).
          extraUnits = [
            "browser-history-agent-token-provision.service"
            "browser-history-backup.service"
          ];
        };
        # Wave 3 (2026-10-14, owner-directed window, storm overrides per the
        # waves-1+4 precedent): pocket-id → Samsung TLC. Stance: the service
        # carries WorkingDirectory=/var/lib/pocket-id (hot-db.md pre-cutover
        # table) → implicit RequiresMountsFor hard-requires the mount; kept
        # (not the caddy treatment) — fail-closed is CORRECT for the SSO
        # backbone's DB (never write the QLC shadow dir through the mount).
        entries.pocket-id = {
          path = "/var/lib/pocket-id";
          cow = true;
          unit = "pocket-id.service";
          # pocket-id-backup reads the sqlite file directly;
          # pocket-id-provision WRITES client-secrets/ under the dataDir —
          # without the anti-shadow wiring a detached Samsung would let it
          # shadow-write OIDC client secrets onto the root fs (the
          # 2026-08-22 secret-desync class, self-inflicted by the tier).
          extraUnits = [
            "pocket-id-backup.service"
            "pocket-id-provision.service"
          ];
        };
        # Wave 2 (2026-10-14, owner-directed window, storm overrides per the
        # waves-1+4 precedent): dnsblockd → Samsung TLC. Stance: the service
        # carries StateDirectory + WorkingDirectory=/var/lib/dnsblockd
        # (hot-db.md pre-cutover table), so the implicit RequiresMountsFor
        # hard-requires the mount; kept (not the caddy treatment) because
        # fail-closed is CORRECT for the sole LAN resolver (never write the
        # QLC shadow dir through the mount). Prepared BEFORE this entry
        # landed: 13 files / 4.88 GB warm-copied with the service up.
        entries.dnsblockd = {
          path = "/var/lib/dnsblockd";
          cow = true;
          unit = "dnsblockd.service";
        };
        # Wave 6 (2026-10-19, owner-directed window): the SHARED PostgreSQL
        # cluster (immich + paperless + miniflux + geometrikks co-tenants,
        # cluster declared in geometrikks.nix) → Samsung TLC. cow=false is the
        # RATIFIED value (hot-db.md snippet + storage.md verdict: large-file
        # fragmentation rationale; WAL provides integrity; dump-only RPO —
        # the cluster leaves @ snapshot coverage with this wave, all four
        # pg_dump legs are the fast restore path). Mounts the PARENT
        # /var/lib/postgresql: postgresql.service carries
        # StateDirectory=postgresql postgresql/17 → both implicit
        # RequiresMountsFor paths resolve through the parent mount (fail-
        # closed — a detached Samsung can never shadow-write WAL to the QLC
        # root). extraUnits = all four pg_dump legs (each reads the cluster
        # over the socket; the anti-shadow wiring keeps them from running
        # unmounted). Bank-sync + paperless-gpt ride plain postgresql.service
        # ordering — no dataDir file access (hot-db.md snippet note).
        # INCIDENT 2026-10-19 04:37 (recovered 2026-10-21 01:51): the
        # "prepared + cut over BEFORE this entry landed" claim was FALSE —
        # hot/postgres was EMPTY at first mount, PG initdb'd a fresh cluster,
        # and all four co-tenant DBs went blank for 2.5 days (immich showed
        # the setup/restore wizard; paperless/miniflux/geometrikks silently
        # empty). Recovered by copying the shadowed clean-shutdown cluster
        # from QLC @ back into the subvol. Residue until reclaim: QLC @
        # var/lib/postgresql/17 (413M, shadowed original) + Samsung subvol
        # 17.empty-incident-20261019. Full narrative: docs/status/. The
        # pre-deploy checks did NOT catch a blank cluster — gate gap queued
        # (docs/todo/storage.md).
        entries.postgres = {
          path = "/var/lib/postgresql";
          cow = false;
          unit = "postgresql.service";
          extraUnits = [
            "immich-db-backup.service"
            "miniflux-backup.service"
            "paperless-db-backup.service"
            "geometrikks-db-backup.service"
          ];
        };
        # Parca continuous profiling (2026-12-09): profile blocks and the
        # debuginfo store churn (GBs per census) and are fully regenerable,
        # so they leave the QLC @ snapshot set. cow=false: deletion must free
        # at once and the server has no integrity to protect (a lost store
        # costs history, never data of record). Stance: parca carries
        # StateDirectory=parca, so its implicit RequiresMountsFor fails the
        # unit closed on a detached Samsung instead of shadow-writing to the
        # QLC root; parca-agent requires the server and stops with it. The
        # state was empty when this entry landed, so the empty-subvol
        # shadow-split landmine cannot spring.
        entries.parca = {
          path = "/var/lib/parca";
          cow = false;
          unit = "parca.service";
          extraUnits = [ "parca-metrics.service" ];
        };
      };
      # User cache subvolumes → Samsung TLC (2026-09-18/19 IO-audit
      # relocation): the nix fetch cache (~8.7 G gitv3+tarballs) leaves the
      # saturated QLC root / @cache-home for users/lars/cache/nix on tlc.
      # Before the FIRST switch: `mv ~/.cache/nix ~/.cache/nix.pre-tlc &&
      # mkdir ~/.cache/nix` (the mount would shadow the old dir); copy the
      # old content back afterwards, then trash it. See
      # modules/nixos/services/hot-user-caches.nix.
      hot-user-caches.enable = true;
      # One-time /data → pool migration (atticd, monitor365, monitor365-archive).
      # Self-neutralizing: ConditionPathExists skips the unit once all sources
      # are migrated; started by deploy.sh after every switch.
      data-to-pool-migration.enable = true;
      # One-time ActivityWatch data → pool migration with symlink cutover.
      # Self-neutralizing: ConditionPathIsDirectory skips the unit once the
      # source is a symlink; started by deploy.sh after every switch.
      activitywatch-data-to-pool.enable = true;
      # Rescue snapshots of @ in /mnt/btrfs-root/.rescue (chattr +a): a
      # survivor tier outside btrbk's .snapshots that globs cannot reach —
      # 2026-09-12: all six local snapshots were glob-deleted by a `sudo
      # btrfs subvolume delete ... @.20260*` that meant `du`.
      btrfs-rescue.enable = true;
      pocket-id-config = {
        enable = true;
        # Resend only delivers from VERIFIED domains — home.lan can never be
        # one. Requires larsartmann.cloud verified in Resend (SPF/DKIM) for
        # delivery beyond the account owner's own address.
        smtp.from = "noreply@larsartmann.cloud";
        provision = {
          enable = true;
          adminUser = {
            username = "lars";
            email = "lars@larsartmann.cloud";
            firstName = "Lars";
            lastName = "Artmann";
          };
        };
      };
      oauth2-proxy-config.enable = true;
      taskchampion-config.enable = true;
      display-manager-config.enable = true;
      # DMS lock-screen PAM services (/etc/pam.d/dankshell{,-u2f}) declared in
      # Nix; DMS settings in platforms/nixos/desktop/quickshell.nix.
      dms-lock-pam.enable = true;
      audio-config.enable = true;
      smart-audio.enable = true;
      focus-new-windows.enable = true;
      shutdown-overlay.enable = true;
      offline-banner.enable = true;
      pink-ribbon-cursor.enable = true;
      niri-desktop.enable = true;
      keepassxc-quick-unlock.enable = true;
      # niri-session-manager (upstream LarsArtmann/niri-session-manager):
      # WantedBy=graphical-session.target + Requires=niri.service. Deliberately
      # left UNconditioned (fail-loud): if anything ever starts
      # graphical-session.target outside a real login again (2026-08-18 class),
      # niri.service's ConditionEnvironment=XDG_SESSION_ID refuses the start,
      # the Requires edge fails the manager — visible in the journal — and the
      # session-boot-audit eval guard names the culprit at eval time. No
      # OnFailure routing is attached on purpose: the zombie-niri tripwire
      # (niri_zombie metric + Gatus "Niri Zombie Session") is the detection
      # layer; a Discord page per 2s restart-cycle would only spam.
      niri-session-manager.enable = true;
      security-hardening.enable = true;
      gatus-config.enable = true;
      # Gate on gatus' Discord webhook: boot-window alert storms, SEV1
      # parent-incident mute, flap collapse, re-arm guard (T-007).
      gatus-alert-relay.enable = true;
      # HTTP health for PostgreSQL + Redis (neither speaks HTTP): the Gatus
      # "PostgreSQL"/"Redis" checks and the PapDashboard dots read it.
      infra-health.enable = true;
      # evo-x2 lists the LAN time server (rpi3-dns) before the public pool;
      # a Pi that is down or not yet synchronised is skipped.
      # Runbook: docs/services/time-server.md.
      time-server.client.enable = true;
      # Continuous profiling: whole-host eBPF CPU sampling (parca-agent) plus
      # the Parca server that stores and serves the profiles at
      # parca.home.lan. The server's state is the hot-db "parca" subvolume
      # (entries above). Runbook: docs/services/parca.md.
      parca.enable = true;
      # CI View: one page with the Actions workflows of every repository of
      # the owner on Forgejo and how their last runs went, at
      # ciview.home.lan. It reads the forge with a read-only token of the
      # owner, which forgejo-ciview-token.service mints and delivers, and
      # keeps what it read in memory. Runbook: docs/services/ciview.md.
      ciview.enable = true;
      # Hydra CI builds the repositories listed here from their Forgejo
      # mirrors and reports each build back to Forgejo as a commit status,
      # at hydra.home.lan. The lint jobset keeps SystemNix's static checks
      # green on every commit; the hosts jobset builds the toplevel of the
      # smaller hosts once an hour (evo-x2's toplevel is too heavy a build
      # for this box: the third jobset only evaluates it); the evaluation
      # jobset instantiates the system derivation of every host, Darwin
      # included, so a commit that breaks an evaluation is red before any
      # deploy or hook reaches it.
      # Runbook: docs/services/hydra.md.
      hydra-ci = {
        enable = true;
        forgejoMirrors.LarsArtmann = config.users.primaryUser;
        jobsets = [
          {
            name = "systemnix-lint";
            repo = "${config.users.primaryUser}/SystemNix";
            only = [
              "statix"
              "deadnix"
              "module-shape-lint"
              "textfile-emission-lint"
            ];
          }
          {
            name = "systemnix-hosts";
            repo = "${config.users.primaryUser}/SystemNix";
            kind = "hosts";
            only = [
              "kaby"
              "broadwell"
            ];
            checkinterval = 3600;
            keepnr = 2;
          }
          {
            name = "systemnix-evaluates";
            repo = "${config.users.primaryUser}/SystemNix";
            kind = "hostEvaluations";
          }
          # The invoice and receipt fact service over the Paperless
          # corpus (services.paperless-facts): every push into its
          # Forgejo repository builds the flake's checks there.
          {
            name = "paperless-facts";
            repo = "${config.users.primaryUser}/paperless-facts";
          }
          # BuildFlow's own flake checks (build, test, format, treefmt,
          # vendor-hash) on every push into its Forgejo repository.
          {
            name = "buildflow";
            repo = "${config.users.primaryUser}/BuildFlow";
          }
        ];
      };
      # The screen of the owner's television at tv.<domain>: the time, the
      # weather, what Home Assistant knows and a few buttons, as one page
      # (plain site, LAN only). Runbook: docs/services/television-dashboard.md.
      television-dashboard.enable = true;
      # Home Assistant meters the display behind the Shelly Plug M Gen3 and
      # prices its energy at hass.home.lan (it signs users in itself, so a
      # plain vHost), and shows what the displays on this host are doing,
      # read from the sampler below. Runbook: docs/services/home-assistant.md.
      home-assistant = {
        enable = true;
        displays.enable = true;
        # Turns on the Nest Audio speaker as a media player, the local
        # speech server, and the clip listener of Caddy at the speaker's
        # address.
        announcements.enable = true;
        # The Health dashboard over the body and activity series the phone
        # uploads (Health Connect, with openScale's weigh-ins), and the nightly
        # copy of the database onto the pool.
        health.enable = true;
        dbBackup.enable = true;
        # Home Assistant's own Overview (/home/overview): the tiles, the
        # shortcuts and the labels the module declares, merged into the
        # frontend's stores at every start.
        overview.enable = true;
        # Home Assistant's own Energy dashboard (/energy) and its summary on
        # the Overview, over the metered plug; seeded at the first start.
        energyDashboard.enable = true;
        # The bedtime, the wake-up time and the time in bed read from the
        # phone, with the Sleep dashboard. Nothing is spoken until the
        # wake-up toggle is switched on there.
        sleep.enable = true;
        # The home location from sops secrets, never from this tree.
        location.enable = true;
        # The GPS zones from a sops secret, never from this tree: Nix adds
        # and updates the declared zones by id at every start, and a zone
        # made in the interface stays until Nix declares it.
        zones.enable = true;
        # The kitchen's Xiaomi temperature and humidity monitor on one
        # Bluetooth connection: every value it pushes is an entity as the
        # frame arrives. The other mode, polled every five minutes, is the
        # switch to flip once the readings are trusted (mode, pollIntervalSeconds).
        xiaomiMonitor.enable = true;
        # The Airspace dashboard (/airspace-3d): the Airspace 3D card over the
        # sensor of the Flightradar24 integration. The integration's entry
        # is added once in the interface (docs/services/home-assistant.md,
        # "Airspace").
        airspace.enable = true;
        # Home Assistant's stricter zone logic (labs preview): a device is
        # inside a zone only while its whole GPS accuracy circle fits
        # inside, and outside once the circle no longer touches it, so a
        # poor-accuracy device near a zone no longer flaps arrivals.
        # Nothing GPS-tracked exists here yet (the companion app reports
        # its own zones and is unaffected); this is the posture for the
        # first tracker that does.
        labsPreviewFeatures = [ "zone.improved_presence_detection" ];
        # The television as a media player, a switch and a notify target,
        # paired without a prompt: its pairing record is written through the
        # root access of pkgs/television before every start. Runbook:
        # docs/services/lg-tv.md.
        television.enable = true;
        # The browser of that television as a remote in Home Assistant: six
        # scripts and the dashboard "TV browser", through one-shot runs of an
        # input client that reads the key of the pairing above. Runbook:
        # docs/services/lg-tv.md, "The browser remote".
        television-browser.enable = true;
      };
      # Samples the monitor (DP-1, with DDC/CI) and the TV (DP-2) every 15 s
      # for Home Assistant; no web surface. Runbook:
      # docs/services/display-telemetry.md.
      display-telemetry = {
        enable = true;
        displays = {
          # The 31.5" LG monitor: it answers DDC/CI on the amdgpu aux bus.
          "DP-1".ddc = true;
          # The LG 65UP75003LF TV: no DDC/CI on this link, connector state only.
          "DP-2".ddc = false;
        };
      };
      # The television's boot hook kept true: the set is compared with the
      # running generation every ten minutes and a difference is applied from
      # here (its hook failed at every boot from 2026-12-18 to 12-21, unseen).
      # Runbook: docs/services/lg-tv.md.
      television-hook.enable = true;
      website-deploy-monitor.enable = true;
      multi-wm.enable = true;
      # Review-only systemd tooling (LAN bypass, no auth) — disabled by
      # default, opt-in for ops review. See modules/nixos/services/.
      systemd-graph.enable = true;
      systemd-timer-monitor.enable = true;
      # Every 6h: self-assign unassigned open issues/PRs across all owned
      # GitHub repos (rides the user's existing gh CLI auth).
      github-auto-assign.enable = true;
      browser-policies = {
        enable = true;
        # KeePassXC-Browser passkeys through managed storage (2026-10-05).
        # The extension ships passkey support disabled and keeps its settings in
        # chrome.storage.local, which is per user-data-dir; a managed policy
        # applies to every Helium profile declaratively. KeePassXC itself needs
        # nothing: passkeys ride Browser.Enabled native messaging.
        # The entries under "3rdparty".extensions.<id> ARE the policies:
        # Chromium's ConfigDirPolicyLoader::Merge3rdPartyPolicy hands the
        # dictionary below the extension id to the extension as-is, so the
        # value sits directly under .settings. The registry-shaped "policy"
        # wrapper that vendor docs show is the Windows registry form; in a
        # config-directory JSON it becomes one bogus policy that fails the
        # extension's schema and is dropped (this policy was inert from
        # 2026-10-05 until the shape was fixed on 2026-12-06).
        # A managed policy replaces ALL of the extension's local settings, so
        # any later customization is declared here too. passkeysFallback hands
        # the ceremony to Helium's native flow when KeePassXC fails or is
        # cancelled. Requires extension >= 1.10.2 (managed-settings race fix
        # #2969); 1.10.4.1 is live. The value is shared with the macOS policy
        # (platforms/common/browser-extensions.nix).
        extraChromiumPolicies = {
          "3rdparty".extensions."${extensionIds.keePassXcBrowser}".settings = keePassXcBrowserSettings;

          # uBlock Origin custom filters + development allowlist, migrated from
          # the retired legacy/ublock-origin tree (2026-12-07). uBO's managed
          # "toOverwrite.filters" replaces the whole "My filters" pane at every
          # launch (Deploying uBlock Origin: configuration), so personal rules
          # go in the asset file, not the dashboard. "toOverwrite" (rather than
          # trustedSiteDirectives) keeps the @@ exceptions scoped to the requests
          # they name instead of disabling uBO on those sites.
          "3rdparty".extensions."cjpalhdlnbpafiamejdnhcphjbkeiagm".toOverwrite.filters = builtins.filter (
            line: line != ""
          ) (lib.splitString "\n" (builtins.readFile ../assets/ublock-custom-filters.txt));
        };
        chromiumExtensions =
          let
            ext = id: name: { inherit id name; };
          in
          [
            # Privacy / Content Blocking
            (ext "cjpalhdlnbpafiamejdnhcphjbkeiagm" "uBlock Origin")
            # Secrets. The id is shared with the managed passkey policy above
            # and the native-messaging manifest (lib/extension-ids.nix).
            (ext extensionIds.keePassXcBrowser "KeePassXC-Browser")
            # Productivity
            (ext "chphlpgkkbolifaimnlloiipkdnihall" "OneTab")
            # Time Tracking
            (ext "nglaklhklhcoonedhgnpgddginnjdadi" "ActivityWatch Web Watcher")
            # Email
            (ext "oeopbcgkkoapgobdbedcemjljbihmemj" "Checker Plus for Gmail")
            # YouTube
            (ext "ckagfhpboagdopichicnebandlofghbc" "YouTube Shorts Blocker")
            (ext "bbeaicapbccfllodepmimpkgecanonai" "BlockTube")
            (ext "mnjggcdmjocbbbhaepdhchncahnbgone" "SponsorBlock for YouTube")
            (ext "enamippconapkdmgfgjchkhakpfinmaj" "DeArrow - Better Titles and Thumbnails")
            (ext "hdannnflhlmdablckfkjpleikpphncik" "YouTube Playback Speed Control")
            (ext "pgpdaocammeipkkgaeelifgakbhjoiel" "YouTube Full Title For Videos")
            (ext "khncfooichmfjbepaaaebmommgaepoid" "Unhook")
            # GitHub
            (ext "hlepfoohegkhhmjieoechaddaejaokhf" "Refined GitHub")
            (ext "nbiddhncecgemgccalnoanpnenalmkic" "GitHub Issue Link Status")
            (ext "ocfdgncpifmegplaglcnglhioflaimkd" "GitHub Better Line Counts")
            (ext "pemednoikdemhakcchcmjlckmepoighb" "GitHub Milestones Timeline")
            (ext "ialbpcipalajnakfondkflpkagbkdoib" "Lovely forks")
            # Development Tools
            (ext "fmkadmapgofadopljbjfkapdkoienihi" "React Developer Tools")
            (ext "jabopobgcpjmedljpbcaablpmlmfcogm" "WhatFont")
            # Translation
            (ext "cofdbpoegempjloogbagkncekinflcnj" "DeepL: translate and write with AI")
            # Social / Content
            (ext "iffnacikcgjlndahdgnckeekdefoafbn" "Reddit Image Opener")
          ];
      };
      steam-config.enable = true;
      discordsync = {
        # Re-enabled 2026-08-15: the locked rev (923d4071) builds clean — the
        # Aug 12 "vendorHash mismatch" was a stale FOD cache entry, since evicted.
        enable = true;
        gcsBucket = "discordsync-backup";
        # Attachment archive (BLOBs) on the mirrored pool — the 2026-09-21
        # re-scope of the Own-tools NVMe→pool leg (the DB stays on NVMe; the
        # Phase-2 hot-db wave owns it). Wires the mount-gated pool leaf, the
        # service's pool gating, and the one-time attachments migrate oneshot
        # (runs at the next deploy: stops the service, rsyncs ~40 GB,
        # checksum-verifies, removes the source).
        attachmentsDir = "/mnt/pool/services/discordsync/attachments";
        # Dump-only RPO leg for the hot-db wave (2026-09-30): once the event
        # store leaves the btrbk `@` snapshot set and with Turso sync
        # free-plan blocked, this nightly gzipped dump (03:45, scheduled
        # AFTER the server's 02:00 GCS-reconcile pass) is its only
        # backup. Registered in backup-coordination + the restic repo.
        dbBackup.enable = true;
        # Immich cross-archive comparison on the /lookup page (ADR-062): the
        # server proxies hex SHA-1 hashes to Immich's bulk-upload-check.
        # The key is NIX-MANAGED (2026-10-25): the root converger
        # discordsync-immich-key-provision mints it directly into Immich's
        # api_key table (peer-auth postgres; scope asset.read + asset.upload)
        # and renders the daemon's env file — no paste step exists. Rotate:
        # rm /var/lib/discordsync/immich-api-env + restart the provisioner
        # (runbook: docs/services/discordsync.md).
        immich.enable = true;
      };

      browser-history = {
        enable = true; # Browser history intelligence server
        # Caddy terminates TLS on this host (reverse_proxy localhost:8087);
        # the browser's truthful https Origin must be honored through
        # X-Forwarded-Proto, or httputil's CSRF attestation check rejects
        # every browser POST as "forged same-origin attestation"
        # (incident 2026-10-15 21:57: first deploy of a b2df343a-era
        # httputil binary took down all browser mutations site-wide).
        trustedProxies = [
          "127.0.0.1"
          "::1"
        ];
        # Nightly sqlite .backup of the server DB onto the pool
        # (browser-history-backup.timer 02:15, cv-backup pattern) — the
        # backup leg of the re-scoped NVMe→pool item (the DB itself stays on
        # NVMe; the Phase-2 hot-db wave owns its placement).
        dbBackup.enable = true;
      };

      # CV — resume generator + career pipeline server (cv.home.lan).
      # Sops: platforms/nixos/secrets/cv.yaml (cv_api_key → CV_API_KEY).
      cv-server = {
        enable = true;
        # Decision gate (2026-11-16 federation batch item 5): ON under the
        # mock provider (hermetic fixtures, zero egress) so the boot
        # decision-gate health surface is live. The W0 unlock flips
        # provider to "jev" AND adds the credential in the SAME change —
        # the eval-time guard refuses a live provider with no delivery
        # path (apiKeyFile / environmentFile / environment entry), so a
        # half-wired config fails the build BY DESIGN. Runbook for the
        # flip: a `jev_api_key` entry in platforms/nixos/secrets/cv.yaml
        # (owner-only sops material — the agent lanes cannot mint it) +
        # decisionmodel.apiKeyFile = config.sops.secrets.<name>.path
        # (the path rides LoadCredential; never interpolate it into a
        # derivation input).
        decisionmodel.enable = true;
        decisionmodel.provider = "mock";
        # Weekly session-validity probe (Mon 09:41): `cv profile accounts
        # --probe --all` against the operator checkout; exit 3 = a session
        # went invalid → onPage failures, alerting instead of apply-time
        # surprises. Adds chromium to the closure (accepted 2026-08-30).
        profileProbe.enable = true;
        # Daily expiry-gated re-login from the SEALED credentials store
        # (09:11, 30 min before the probe proves the fresh session; the run
        # only ACTS on sessions not fresh or expiring within leadDays). This
        # is the app's own login loop: portal passwords live ONLY in
        # /var/lib/cv/data/credentials-store (sops carries the master key),
        # so once the owner seeds a password at
        # https://cv.home.lan/admin/credentials/ every later refresh is
        # unattended. Unseeded platforms exit 10 (green via
        # SuccessExitStatus, journal WARN) — never paged.
        relogin = {
          enable = true;
          # cv_stored_logins / cv_relogin_last_result textfile metrics — the
          # store's emptiness stays VISIBLE instead of journal-only.
          metrics.enable = true;
        };
      };

      # cvagent — daily scan + mesh export into the CV checkout
      # (Code-To-CV-Agent) PLUS the read-only dashboard (cvagent.home.lan,
      # protected vHost — owner directive 2026-11-10). Runbook:
      # docs/services/cvagent.md.
      cvagent.enable = true;

      # InboxClean — Gmail AI assistant dashboard (inbox.home.lan).
      # Sops: platforms/nixos/secrets/inboxclean.yaml (gmail credentials.json).
      # Runbook: complete the one-time OAuth flow (see modules/nixos/services/
      # inboxclean.nix header), then flip sync.enable = true.
      inboxclean = {
        enable = true;
        # OAuth tokens exist for main + work (verified via /health 2026-09-02),
        # so the sync timer is live (runbook step 5).
        sync.enable = true;
        # Gmail-attachment archiving into Paperless (uploads ride the sync
        # hook; ledger + checksum dedup make it idempotent). LIVE since
        # 2026-09-02: API token provisioned via `paperless-manage
        # drf_create_token admin` and pasted into
        # platforms/nixos/secrets/inboxclean-paperless.yaml. Keep the sops
        # value and this flag in sync — PAPERLESS_URL without a real token
        # is a config Rejection at every inboxclean process start (web +
        # sync crash). Runbook: modules/nixos/services/inboxclean.nix header.
        paperless.enable = true;
      };

      # PapDashboard — alert hub: Gatus ingests trigger/resolve events, the
      # insight enricher correlates storms, pulls journal + metrics evidence,
      # and asks FastFlowLM (NPU) for root-cause analysis. Outbound Discord
      # is filtered to insights only (raw Gatus alerts still flow directly).
      papdashboard = {
        enable = true;
      };

      browser-history-agent = {
        enable = true; # Extract local browser history → push to server
        serverUrl = "https://history.${config.networking.domain}";
        machineId = "evo-x2";
        # The prod DB has multiple bring-up users — the provisioner must
        # attribute the agent token to lars's Pocket ID identity.
        tokenUserEmail = "lars@larsartmann.cloud";
      };

      # Disk usage monitoring with desktop notifications at thresholds
      disk-monitor = {
        enable = true;
      };

      # NVMe SSD health monitoring with desktop notifications for critical events
      nvme-health-monitor = {
        enable = true;
        device = "/dev/disk/by-id/nvme-Lexar_SSD_NQ790_2TB_QBC838R010854P220C";
      };

      # OpenSEO — self-hosted SEO suite (rank tracking, keyword research, backlinks)
      # GSC OAuth client lives in gcloud project toms-343020 (org project — see docs/services/openseo.md)
      openseo = {
        enable = true;
        googleSearchConsole.enable = true;
        aiFeatures.enable = true;
      };

      # SearXNG — privacy-focused metasearch engine
      searx.enable = true;

      # Dual-WAN with MPTCP and route health monitoring
      # DISABLED: route-health-monitor evicts the eno1 default route on transient
      # ISP probe failures (2s timeout to 1.1.1.1), pinning traffic to WiFi-only.
      # Also ECMP would split packets over the metered phone hotspot.
      # Use services.wifi-failover instead: standby failover, one default route
      # at a time (no ECMP). Cable carrier trigger: deletes the pinned eno1
      # default route on carrier loss so the NM WiFi route (metric 100) takes
      # over, restores it when the cable returns (without it, pulling the cable
      # blackholes ALL traffic: kernel routes are NOT removed on carrier loss,
      # so the metric-0 static default outranks the connected wlan0 route
      # forever). Uplink reachability trigger (2026-11-29): 30 s of silence
      # from two targets through eno1 AND a verified fallback demote the pinned
      # route; a 2 s blip never does. Runbook: docs/services/wifi-failover.md.
      dual-wan.enable = false;

      wifi-failover.enable = true;

      # Mullvad VPN daemon — DISABLED.
      # talpid_dns periodically overwrites /etc/resolv.conf even when disconnected,
      # breaking dnsblockd resolution every ~90s. Re-enable manually only when needed:
      #   mullvad-vpn.enable = true; mullvad dns set custom 192.168.1.150
      mullvad-vpn.enable = false;

      # Centralized AI model storage (/data/ai/)
      ai-models.enable = true;

      # AI inference stack — llama.cpp (ROCm wrappers), gpu-python, AI tooling
      # (ollama REMOVED 2026-10-12, owner directive: bad abstraction on top
      # of llama.cpp — never re-add; see docs/services/llama-chat.md)
      ai-stack.enable = true;

      # FastFlowLM NPU LLM server — socket-activated, OpenAI-compatible.
      # DISABLED 2026-11-05 (owner directive: "I am sick of it"; resolves the
      # docs/todo/services.md [decision] "intended state on evo-x2" row).
      # Evidence (live 07:22 diagnosis): flm-real streamed the 22.6 GB
      # Qwen3.6-35B model off nvme0n1 at 20-30 MB/s (~750 random-read IOPS,
      # 11.6 GB re-read in 6.5 min, disk at 100% util, PSI io some ~47%)
      # because the unit's 32G/40G cgroup ceilings pinned the ~34 GB working
      # set (24.9 GB shmem + model cache) permanently above memory.high:
      # the kernel reclaimed the model's pages faster than they could stay
      # cached, so every token batch re-faulted weights from disk. Module
      # ceilings raised 32/40 -> 48/56G for any future re-enable; re-enable
      # = flip to true + deploy, then verify PSI io drains <20 once warm.
      # Consumer impact: PMA auto-commit falls back to heuristic messages
      # (OPENAI_BASE_URL now points at the dead :52625; graceful fallback
      # proven through every guard-sacrifice dark window), post-deploy-check
      # skips the flm E2E leg when the units are absent, and the memory
      # guard's flm sacrifice/restore legs are cleared at its block below
      # (empty lists = the designed observe-only mode).
      # Historical: model was 21.6 GB mmap'd from /data/ai/models/fastflowlm;
      # cold loads on first request, idle-unloads after 1h, OpenAI-compatible
      # at http://127.0.0.1:52625/v1. Embeddings were served by llama-rag
      # (below), not FastFlowLM; co-loading embed-gemma via --embed 1 was
      # broken (xrt ENOMEM).
      fastflowlm.enable = false;

      # gatus-coverage exemption (carried by the fastflowlm module while it
      # was enabled): the PMA env still names :52625 (OPENAI_BASE_URL at the
      # deliberately-dead flm endpoint). NEVER probe it: the port is dead by
      # design until flm returns or the env is re-pointed.
      gatus-coverage-audit.allowPorts = [ ports.fastflowlm ];

      # llama.cpp VLM server (iGPU, socket-activated): the vision model
      # visionreviewd reviews with. Public port 8127, OpenAI-compatible at
      # /v1/chat/completions. The model answers only with an output budget
      # above its thinking (80 tokens return empty content, 3000 the
      # description); visionreviewd sends no limit.
      # accelerator = "igpu" since 2026-12-05 (the model in GTT on the HIP
      # build, llama-chat's flags; sandbox-soaked, real vision request probed)
      # -- see the llama-vlm.nix header for the ROCm wedge history and the
      # soak-test rule before killing any manual server. The second server,
      # cap (a caption fine-tune), was removed on 2026-12-13 after the health
      # hub's boot-time sweep cold-loaded both for three probes each.
      llama-vlm = {
        enable = true;
        accelerator = "igpu";
        servers = {
          e4b = {
            port = ports.llama-vlm-e4b;
            backendPort = ports.llama-vlm-e4b-backend;
            modelPath = "/data/ai/models/jan/llamacpp/models/Gemma-4-E4B-Uncensored-HauhauCS-Aggressive-Q8_K_P/model.gguf";
            mmprojPath = "/data/ai/models/jan/llamacpp/models/Gemma-4-E4B-Uncensored-HauhauCS-Aggressive-Q8_K_P/mmproj.gguf";
            # Stable /v1/models id: the default is the raw model path, which
            # visionreviewd's config and doctor model check would otherwise
            # have to embed verbatim.
            extraArgs = [
              "--alias"
              visionreviewdModel
            ];
            keepAlive = "1h";
            memoryMax = "16G";
          };
        };
      };

      # visionreviewd — event-sourced UI review daemon (vision-review-agent).
      # Reviews the website-fleet screenshots with llama-vlm's e4b model:
      # baseUrl points at the socket-activated server (ports.llama-vlm-e4b,
      # on the iGPU since 2026-12-05). llamaServer.enable stays FALSE: the
      # upstream llama unit would re-introduce an always-on ~10 GB model
      # server this host already solved with llama-vlm's idle-unload sockets
      # (and the ROCm llama.cpp path has a wedge history here; see
      # llama-vlm.nix header).
      #
      # Screenshots come from the website-fleet pipeline (scripts/shoot-sites.sh
      # in the vision-review-agent repo writes under
      # ~/.local/share/vision-review-agent/screenshots/<site>/); the daemon
      # CANNOT read them: the unit's DynamicUser cannot traverse the 0700 home,
      # so every pass since activation found views=0 (status report 2026-12-11
      # 00:42, F3 and F4; fix direction: bind the screenshots directory
      # read-only into the unit, or run the daemon in the user layer).
      #
      # The journal and
      # reviews live in the service StateDirectory (/var/lib/visionreviewd) —
      # a fresh event history, deliberately separate from the 2026-09-19
      # user-space journal that the manual monthly passes still own. No
      # secrets in this config (loopback llama, keyless), so environment.etc
      # is the honest home for it; revisit if an API key ever appears.
      vision-review-agent.enable = true;
      vision-review-agent.configFile = "/etc/visionreviewd/config.json";

      # llama.cpp RAG stack — embeddings (bge-m3) + reranking (bge-reranker-v2-m3)
      # on the GPU (ROCm). Two lightweight llama-server instances, always-on.
      # Replaces the previous plan to use Ollama for embeddings — Ollama does
      # NOT support reranking (issue #3368). Using llama-server for both keeps
      # the RAG stack on a single Nix-native engine, zero Docker.
      # Model GGUFs are auto-fetched into /data/ai/models/gguf/ at activation
      # by the llama-rag-model-fetch oneshot.
      # DISABLED 2026-09-16: the 20260911 nixpkgs llama.cpp build wedges both
      # servers at "model vocab missing newline token" — 94% single-thread CPU
      # spin forever, /health 503 (3/3 repro, the 2026-09-14 regression).
      # "systemctl stop" is not containment on this host (stc re-arms the
      # units on every deploy — they burned 2 cores for 26h straight).
      # Containment lifted 2026-09-18: the module pins llama.cpp to the
      # 0.3.0 build (rev-pinned `nixpkgs-llama-rag` input) — functionally
      # verified serving bge-m3 embeddings live. Goes ACTIVE at the next
      # deploy. Re-disable if the spin signature ever reappears on the
      # pinned build; drop the pin once 0.4.0+ is fixed upstream.
      # ESCAPE CONDITION FIRED 2026-09-18 (freeze #5): the PINNED 0.3.0 build
      # (store path sj4rpa8y…, correct HSA_OVERRIDE env) spins IDENTICALLY
      # under the systemd units — systemd accounting: 2h33min CPU over 2h43min
      # wall (~94% ×2), 8.6G written per lifecycle, wedged right after the
      # vocab warning from 11:28 (gen-784 re-enable) until the 15:27 freeze;
      # replayed at 15:34 on the post-freeze boot until SIGSTOPped by hand.
      # The one-off direct-run verification was INSUFFICIENT evidence — it ran
      # outside the unit context (deviceCgroup/GPU state differ) and passed
      # while the unit wedges. Re-disabled; do NOT re-enable until the spin is
      # root-caused at the llama.cpp/ROCm layer (bisect upstream, or verify via
      # `systemd-run` with the unit's exact sandbox + a 10-min soak under the
      # real service units — not a shell direct-run).
      # RE-ENABLED 2026-10-10 (owner demand: fix the dark RAG check): same
      # byte-identical pinned 0.3.0 build, now on kernel 7.2.9 (three
      # kernels since the disable; the suspect set is kernel/GPU-state).
      # The root+quiet-IO soak (scripts/llama-rag-soak.sh) could not run
      # (root-gated); the REAL units' own post-deploy watch (>=15 min
      # CPU-time deltas + /health + /v1/embeddings) is the empirical gate.
      # RE-DISABLE IMMEDIATELY on the spin signature: CPU time climbing
      # while /health stays 503 past the vocab-warning line.
      llama-rag.enable = true;
      # The reranking leg (bge-reranker-v2-m3 on :8849), ON since 2026-12-27.
      # Its consumer is hermes's Mnemosyne memory: the nightly reindex job
      # and every memory search rerank through this port (rerank.env). The leg
      # was off from 2026-10-02 as "consumerless", and for all that time the
      # hermes cron job spawned its OWN reranker, and whenever the embeddings
      # unit was wedged its own bge-m3, as the hermes user (no memory cap, no
      # restart policy, holding these ports: the 2026-09-18 and 2026-11-07
      # incidents). Owner decision 2026-12-27: NixOS serves both servers and
      # hermes starts none. The unit, both Gatus checks, the signoz rule and
      # the post-deploy probe follow this switch.
      llama-rag.reranker.enable = true;

      # Boot-time IO-PSI admission barrier for the cold-reader fleet —
      # wired 2026-11-05 after freezes #47/#48 (the package + its psi-wait
      # twin had sat unwired since 2026-10-17 while every recovery boot
      # re-armed the storm). Gates llama-embeddings, llama-reranker and
      # nsfw-classifier behind a calm-window wait; fastflowlm + llama-vlm
      # backends carry their own psi-wait-gate ExecStartPre (wait, never
      # refuse — socket clients see slow answers). Kill-switch for the
      # whole gated fleet: systemctl stop post-crash-calm-gate.
      post-crash-calm-gate.enable = true;

      # llama.cpp chat server — the interactive brain for InboxClean's
      # dashboard /chat (see modules/nixos/services/llama-chat.nix for why
      # it is socket-activated, runs on the iGPU since 2026-11-28, and is
      # not FastFlowLM/Ollama; runbook:
      # docs/services/llama-chat.md). Serves the Qwen4-35B-A3B-Uncensored
      # brain (`qwen4-35b-a3b-uncensored` since 2026-12-11) with native tool
      # calls at 127.0.0.1:8850/v1.
      #
      # RE-ENABLED 2026-11-18 per the module's own return recipe: BOTH
      # pairing requirements are now met — (1) the guard ioPause pattern
      # entry landed 2026-11-03 ("the re-enable-day guard"), and (2) the
      # on-demand activation design (freeze-41 report item 30) is
      # implemented in the module: socket-activated (llama-vlm pattern) —
      # public :8850 socket → per-connection socat bridge → psi-wait-gated
      # backend on private :8851, idle TTL 60 min, ensure-timer RETIRED.
      # Nothing cold-loads at boot or at deploy; the primary model's cold load
      # fires only on first client traffic and only outside io-PSI storms. The
      # crmpeople extraction half (LLM signature extraction via ai-meter)
      # needs this backend; InboxClean /chat + paperless-gpt extraction
      # (auto-follow, 2026-11-10 directive) return with it.
      #
      # DISABLED 2026-11-03 (owner directive: "we shouldn't crash at all" —
      # 5 consecutive WDT cuts Nov 2-3). Evidence ledger: llama-server
      # OOM-killed in freezes #34/#38/#43 (41.7 GB VM, adj 300 — the
      # kernel's preferred victim at every memory cliff); the 23.4 GB GGUF
      # cold page-in off the QLC is the boot-time storm seed (#40: ~110 GB
      # of reads in the first 75 min); llama-chat-ensure.timer re-arms it
      # at boot-second 8 and every deploy re-arms the owner's manual stops
      # (freeze-4 rule strikes 1-5: Oct 31 owner stop → Nov 2 gen-968
      # re-arm → cuts #39/#40/#43/#44). ai-meter's llama-chat upstream
      # 502s while disabled; InboxClean /chat degrades gracefully. To
      # re-enable: flip to true + deploy — pair it with the guard
      # ioPause pattern entry (memory-emergency-guard) and an on-demand
      # activation design (freeze-41 report item 30) so it never
      # cold-loads into a storm again. [Both halves landed — see above.]
      llama-chat.enable = true;

      # iGPU (2026-11-28, owner directive 2026-11-27: "ALL AI models should
      # be ran on iGPU or NPU and NEVER on the CPU"): the HIP llama.cpp build
      # with every layer resident in GTT. The freeze-#5 ROCm wedge was
      # attributed upstream to the mmap load path (llama.cpp #19482) and the
      # 1.0.0 build escapes it (load_mode none) — verified under the
      # unit-shaped sandbox BEFORE this flip:
      # docs/status/2026-11-28_03-20_llama-chat-igpu-flip-hip-build-verified.md.
      # Rollback = "cpu".
      llama-chat.accelerator = "igpu";

      # 4 inference slots (2026-12-15, owner directive "set it to min 4";
      # overrides the soak gate recorded in docs/services/llama-chat.md
      # "Slots": the 2026-12-11 Qwen4 arms never completed, a load-time
      # stall under memory pressure that the record says does not track
      # the slot count, unlike the 2026-11-25 request-time wedge, which
      # the explicit count + --no-kv-unified avoid). Renders --parallel 4
      # --no-kv-unified and a 819200 total context: each slot keeps its
      # own 204800-token window, q8_0 KV pins about 8.4 GiB of GTT over
      # the 26.4 GiB of weights. ai-meter's slot_only gate derives
      # max_concurrency 4 from this line (derived, not hand-copied).
      # Deploy into a calm window: the load wants about 45 GiB of
      # MemAvailable (38.8 GiB at edit time). Rollback: drop this line
      # (default 1).
      llama-chat.slots = 4;

      # Brain (2026-12-11, owner directive: the default AI model is
      # Qwen4-35B-A3B-Uncensored-AD-Q5_K_M): set in the module defaults
      # (modelPath, alias, loadMode, memoryMax — scripts/bench-cold-load.sh
      # derives its model from that same line). Load mode mmap +
      # --lazy-mode on keeps the 15.36 GB n-gram table of shard 2 on disk:
      # 28.28 GB in GTT and 141 s to /health under the unit-shaped sandbox,
      # against 43.65 GB resident and 713 s for `llama-chat.loadMode =
      # "none"` the same day. Rolling the brain back = restore the four module
      # defaults in one commit (Qwen3.6 path, alias, `loadMode = "none"`,
      # `memoryMax = "48G"`) with the pins that name them, then deploy (the
      # Qwen3.6 file stays on disk; no single swap commit exists).

      # Tuning on the iGPU posture (2026-12-08, community Strix Halo
      # recipes; owner directive "TRY"). Both are UNMEASURED on this box:
      # the A/B fell into an IO storm (io PSI some ~70%), so the gain or loss
      # is read from the passive probe after the deploy:
      #   journalctl -u llama-chat.service --since "-6h" -o cat \
      #     | grep -E 'tokens per second'
      # against the 2026-12-08 baseline (decode 32-39 tok/s, prefill 588-738
      # tok/s). Rollback = delete the line.
      #
      # rocBLAS through hipBLASLt: the nixpkgs rocblas 7.2.4 the unit loads
      # dlopens libhipblaslt.so.1 (rpath) and honours ROCBLAS_USE_HIPBLASLT;
      # the hipblaslt 7.2.4 store path ships gfx1151 code objects. The one
      # thing verified so far is that the "on" arm runs a prompt-processing
      # benchmark to completion without a rocBLAS error.
      llama-chat.rocblasHipblaslt = true;
      # q8_0 KV cache. Qwen4-35B-A3B is hybrid, like the Qwen3.6 brain before
      # it: by the GGUF header's shapes 10 of 41 layers keep KV at
      # ~20 KiB/token, so the 200k window drops from ~4.1 GiB to ~2.1 GiB and
      # a KV read only rivals the active-weight read near full context. No
      # speed gain is expected at the measured real turn (4.9k tokens); the
      # saving is GTT. The router passes the key to every preset (Bonsai too).
      # Verified in the server's own log 2026-12-11: 1360 MiB of KV for
      # 131072 cells at q8_0 (the then-default; 204800 cells scale by the
      # cell count to about 2.1 GiB).
      llama-chat.kvCacheType = "q8_0";

      # Second brain on the SAME unit, zero cost until a request names it:
      # llama.cpp router mode (2026-12-06) keeps the router weightless and
      # spawns a child llama-server for whichever model a request names, so
      # adding a model is one option entry — no second port, no resident
      # weights, and an idle model is unloaded by --sleep-idle-seconds.
      # Bonsai is a ternary 27B reasoning model (7.7 GB at Q2_0, 262K native
      # context); the model card's serving recipe is -ngl 99 -fa on -c 32768
      # and it thinks by default (xhigh effort), so there is no thinking
      # override here — that override is the primary preset's. Soaked under
      # the unit-shaped sandbox 2026-12-11 with the unit-wide load mode
      # (`mmap` + `--lazy-mode on`): /health in 25 s, n_ctx 32768, a one-word
      # answer with its reasoning block at 20 tok/s, cgroup peak 8.6 GB.
      llama-chat.router.models."bonsai-2.5-27b-q2_0" = {
        path = "/data/models/llm/Ternary-Bonsai-2.5-27B-GGUF/Ternary-Bonsai-2.5-27B-Q2_0.gguf";
        ctxSize = 32768;
        preset = {
          # llama.cpp's default min-p (0.05) truncates this model's
          # distribution; the card pins 0 alongside temp 1.0.
          min-p = 0;
        };
      };

      file-and-image-renamer = {
        enable = true;
        watchPaths = [
          "/home/${config.users.primaryUser}/Downloads"
          "/home/${config.users.primaryUser}/Pictures"
        ];
        syntheticModel = "syn:small:vision";
        syntheticApiKeyFile = config.sops.secrets.file_renamer_synthetic_api_key.path;
      };

      libinput = {
        enable = true;
        mouse = {
          accelProfile = "flat";
        };
        touchpad = {
          tapping = true;
          naturalScrolling = true;
          disableWhileTyping = true;
          clickMethod = "clickfinger";
        };
      };

      fstrim.enable = true;

      signoz = {
        enable = true;
        # GCP Cloud Monitoring ingestion (self-hosted variant of SigNoz's
        # documented GCP integration; receiver = googlecloudmonitoring on
        # the existing collector). Project set + presets derive from the
        # Google-Cloud-Inventory 2026-09-20 report (live resources only).
        # GO-LIVE RUNBOOK (steps 1-4) EXECUTED 2026-09-29: SA
        # signoz-integration@lars-artmann created, monitoring.viewer granted
        # on all 16 projects, real key rotated into sops
        # (platforms/nixos/secrets/signoz-gcp-monitoring.yaml), 16/16
        # projects verified HTTP 200 with live series AS the SA.
        #
        # HISTORY: disabled 2026-09-29 (containment, first deploy carrying
        # it): the "placeholder key fails 403 at scrape time, non-fatal"
        # assumption was FALSIFIED live — the token fetch answers 400
        # invalid_grant at receiver Start() (account not found), which is
        # FATAL for the whole collector (start-limit-hit, ALL telemetry
        # ingestion dark). Re-armed 2026-10-27 once the real key was in
        # sops — and the re-arm deploy hit a SECOND fatal (receivers shipped
        # without project_id: InvalidArgument "got: projects/" at Start-time
        # descriptor prefetch → collector start-limit-hit again). Fix:
        # signoz.nix mkReceiver now bakes project_id per receiver. Post-
        # deploy verification checklist:
        # docs/services/signoz-gcp-monitoring.md (journal 400/invalid_grant
        # AND "got: projects/" must NOT appear; receiver label present in
        # :8888/metrics).
        gcpMonitoring = {
          enable = true;
          projects = {
            # Cloud Run services (12 projects with running services)
            nobletary.cloudRun = true;
            "skylines-one".cloudRun = true;
            issue-shield.cloudRun = true;
            issuesafe.cloudRun = true;
            lars-software.cloudRun = true;
            "artmann-technologies".cloudRun = true;
            law-gov-pl.cloudRun = true;
            myfitment-app.cloudRun = true;
            swetty-swipper.cloudRun = true;
            re-cycular.cloudRun = true;
            deepbackup.cloudRun = true;
            toms-343020.cloudRun = true;
            # Cloud Functions (4 projects with ACTIVE functions)
            deepbackup.cloudFunctions = true;
            autocont-34d1e.cloudFunctions = true;
            lars-artmann.cloudFunctions = true;
            "skylines-one".cloudFunctions = true;
            # Cloud Storage (projects with live data or meaningful size)
            discordsync-backup.storage = true;
            signal-backups.storage = true;
            swetty-swipper.storage = true;
            issue-shield.storage = true;
            nobletary.storage = true;
            "artmann-technologies".storage = true;
            lars-artmann.storage = true;
            "skylines-one".storage = true;
            deepbackup.storage = true;
          };
        };

        # The PBX's stalwart OTLP exporter reaches this collector through
        # the netbird tunnel only, so the receiver must answer on a
        # non-loopback address; the exposure guard is the INTERNAL
        # FIREWALL (netbird's openInternalFirewall trusts the tunnel
        # interface; the external zone stays blocked), not the bind.
        settings.collector.host = "0.0.0.0";
      };

      # 2026-08-31 coverage audit: registry asserting every service is FULLY
      # registered with SigNoz (traces/logs), eval-time wiring checks + a
      # runtime freshness collector + Gatus/SigNoz alerting.
      signoz-coverage = {
        enable = true;
      };

      # 2026-10-27 migrator-gap guard: audit applied ClickHouse migration
      # state against the list extracted from the PINNED collector source —
      # a known incremental-sync migration without a finished row is the
      # 1010 squash-gap class (docs/services/signoz.md).
      signoz-migrator-guard = {
        enable = true;
      };

      # 2026-10-20 evaluator deadman: external journal-recency heartbeat for
      # the SigNoz rule evaluator (silent evaluator = every SigNoz rule
      # blind; pages via gatus, which survives evaluator death).
      signoz-evaluator-deadman = {
        enable = true;
      };

      gpu-active = {
        enable = true;
      };

      system-health = {
        enable = true;
        # searxng-secret-key is a one-shot secret generator whose unit uses
        # the default Type=simple (not oneshot), so the enabled-but-inactive
        # detector cannot exclude it structurally — it is legitimately
        # inactive after seeding the secret. Fixing the Type belongs to the
        # searxng module (services todo). The other three are benign
        # permanently-idle shapes: ModemManager (no WWAN modem on this
        # host), NetworkManager-dispatcher + mandb (event/timer-triggered,
        # inactive between runs).
        enabledInactiveAllowlist = [
          "searxng-secret-key.service"
          "ModemManager.service"
          "NetworkManager-dispatcher.service"
          "mandb.service"
        ];
      };

      # 2026-08-22 kernel-freeze prevention: stops the FastFlowLM backend
      # when MemAvailable/zram enter the pre-freeze zone (see module header
      # for the full incident narrative).
      memory-emergency-guard = {
        enable = true;
        # fastflowlm DISABLED 2026-11-05: the DEFAULT sacrifice/socket lists
        # below name its (now absent) units (stop would no-op, restore would
        # fail against the missing socket). Empty sacrifice lists made the
        # guard observe-only; the 2026-12-20 incident (one bash at 130 GB in
        # an SSH session scope, 40 min of reclaim livelock, manual power
        # button) is what memoryKill below closes. The guard still stops no
        # socket/sacrifice unit here.
        sacrificeUnits = [ ];
        socketUnits = [ ];
        # 2026-12-20 incident: memory-zone trips SIGKILL the largest leaf
        # unit cgroup (memory.current + memory.swap.current; desktop and
        # control-plane units protected) outside the 600 s socket cooldown,
        # and request a graceful reboot if MemAvailable stays below the
        # absolute floor with swap exhausted for reboot.afterSeconds (120 s;
        # owner ruling: graceful preferred if possible; a failed request
        # falls back to forced reboot). watchdogd's meminfo reboot is
        # disabled on swap hosts and the 90 s WDT never fires while the
        # kernel keeps scheduling watchdogd.
        memoryKill.enable = true;
        memoryKill.reboot.enable = true;
        # Zone-6 action split (2026-10-28 §7.1a RATIFIED, plan §10 design):
        # IO-class trips SIGSTOP headless driver trees (never-PTY invariant)
        # instead of stopping the LLM sockets — wrong-tool 4x proven. Live
        # with the next deploy; VM-test legs in tests/test-memory-emergency-guard.nix.
        ioPause.enable = true;
      };

      # 2026-10-04 freeze #8–#14 prevention: flips amd_pstate
      # active→guided at the thermal ceiling and back when cool (module
      # header has the incident narrative; runbook docs/services/
      # thermal-pstate-guard.md).
      thermal-pstate-guard = {
        enable = true;
      };

      # 2026-10-10 near-freeze prevention: SIGKILLs any bun process past
      # 16 GiB VmRSS — the qmd-mcp bun runtimes agent sessions spawn are
      # plain user processes no systemd unit can cap, and `bun test` hit
      # ~70 GB with no natural ceiling (module header has the narrative;
      # runbook docs/services/bun-memory-watchdog.md).
      bun-memory-watchdog = {
        enable = true;
      };

      # 2026-11-06 observability leg for parked trash (storage.md row):
      # 55G sat invisible in ~/.local/share/Trash for a month. Companion to
      # the trash-prune user timer (30d age expiry) and pre-deploy §20.
      trash-metrics = {
        enable = true;
      };

      # 2026-11-07 reservation-pressure observability (monitoring row, from
      # the b0d70d73 cascade postmortem): top-5 VmSize gauges so ballooning
      # announces itself BEFORE the swap-exhausted kill pass.
      vm-top-metrics = {
        enable = true;
      };

      # GitHub Actions canary watchdog for the domains repo (2026-10-17):
      # treats runner-health.yml's every-30-min scheduled run as the
      # Actions-liveness canary from OUTSIDE Actions — the 2026-06→08
      # billing block went unnoticed ~8 weeks because every watcher lived
      # inside the thing that died. Check program = the domains flake's
      # ci-watchdog app (single source of truth); runs as the primary user
      # so gh reads its token from ~/.config/gh (module header + runbook
      # docs/services/ci-watchdog.md).
      #
      # RETIRED 2026-11-08 (health-alert sweep): the canary premise is
      # GONE — every domains GitHub workflow is state=disabled_manually
      # (runner-health.yml last ran 2026-10-17, failure, carrying the
      # stale billing annotation from the retired block era) while
      # Actions itself is HEALTHY (deploy/terraform legs ran green
      # 2026-11-05; only Dependabot still "active"). The watchdog paged
      # every 30 min on that frozen run. Re-enable ONLY repointed at a
      # forge-side scheduled canary (none exists yet — .forgejo ci.yml is
      # push-triggered only; queued docs/todo/monitoring.md).
      ci-watchdog = {
        enable = false;
        checkProgram = inputs.domains.apps.${pkgs.stdenv.hostPlatform.system}.ci-watchdog.program;
      };

      # 2026-08-22 stability plan: bounding heavy-job demand (flock queue
      # `heavy-job` wrapper; build memory is separately bounded via
      # nix-daemon MemoryHigh in networking.nix).
      workload-admission = {
        enable = true;
      };

      # 2026-08-22 stability plan: local SEV1 escalation — DMS notification
      # + fullscreen overlay for guard-trip/guard-dead/infra-criticals when
      # a graphical session is online (Discord stays the phone channel).
      sev1-escalation = {
        enable = true;
      };

      # Kith CRM — LarsArtmann's own event-sourced CRM, the Twenty
      # replacement. Twenty was fully retired 2026-10-08 (module deleted with
      # the Docker removal; its data stayed on disk in /data/docker until the
      # manual reclaim — docs/todo/services.md).
      crm-server = {
        enable = true;
      };

      # summit-planner — conference-attendance & budget planner (Go +
      # go-cqrs-lite, passkey-gated). Served LAN-wide at
      # https://summit-planner.home.lan (owner directive 2026-12-03: ALL
      # services reachable); the unit binds loopback, Caddy is the door,
      # and the app's own WebAuthn passkeys own auth. Runs as the primary
      # user against the adopted-in-place ~/.config/summit-planner data
      # (crm doctrine; the dev DB is the seed data). Runbook:
      # docs/services/summit-planner.md.
      summit-planner = {
        enable = true;
      };

      # Hermes AI Agent Gateway (Discord, cron jobs, messaging)
      hermes = {
        enable = true;
        # Read-only view of the primary user's projects, mounted at
        # /home/hermes/workspace/projects. The agent reads the real code and
        # clones into its writable workspace to make changes (upstream
        # worktree isolation) — it can never modify lars' checkouts.
        projectsDir = "/home/${config.users.primaryUser}/projects";
      };

      # Crush Daily — AI-powered development insights from Crush databases
      crush-daily = {
        enable = true;
        # Consumer-side vendorHash shim (attrset form, 2026-10-14 doctrine),
        # FOLLOWERS class per the wave4 ruling (docs/todo/upstream.md):
        # crush-daily.inputs.nixpkgs.follows = root nixpkgs, so the module
        # tree resolves under ROOT's go toolchain (0a961f2) while upstream's
        # own bake (vendorHash.nix, their lock c5553051) can never match —
        # pushing our hash upstream would break their build. Stale again at
        # locked rev 7d7e81ae (specified 4ARBfwLD, measured got NxeVJQ, §11
        # FOD evidence 2027-01-01). Drop when the un-follow [decision] lands
        # or upstream aligns its lock with the root graph; re-measure at
        # dispatch, never paste from the todo row.
        package = pkgs.crush-daily.overrideAttrs {
          vendorHash = "sha256-NxeVJQ2QV+uGk+873fXjEd/CtVIyS1Sy+KLMZe25llM=";
        };
        environmentFile = config.sops.templates."crush-daily-env".path;
        # Run as the primary user so the collector can read per-user crush state
        # from /home/${primaryUser}/.local/share/crush/. The default upstream
        # system user (crush-daily) cannot traverse /home on this system
        # (mode 700 + ACL mask ---) so `crush projects --json` returns an empty
        # list and "collect done projects=0" forever.
        runAsUser = config.users.primaryUser;
        # Conversational assistant at https://daily.<domain>/chat (upstream
        # ADR 0008, shipped 2026-12-08). It reuses the SAME LLM key as the
        # insights leg — the sops crush-daily-env template above already
        # carries CRUSH_DAILY_LLM_API_KEY, so there is nothing new to
        # provision — and streams answers over a per-conversation SSE
        # channel while grounding them in a digest of the last 7 collected
        # days. Stated explicitly rather than relying on the app default:
        # this block is where an operator reads what the host actually does,
        # and it is where chat gets switched off if the token spend is ever
        # unwanted. Transcripts land in /var/lib/crush-daily/chat.db and the
        # nightly backup leg below covers them alongside the event store.
        chat = {
          enable = true;
          groundingDays = 7;
        };
        # Nightly online SQLite backup onto the HDD pool (enabled 2026-11-02).
        # Before this the 38 MB event store — the only durable state, and the
        # source of every report and all LLM text — had NO scheduled copy at
        # all. The directory is pool-resident on purpose: a copy under
        # /var/lib/crush-daily/backups would die with the disk it protects.
        # The module adds the mount-gated leaf unit (crush-daily-backup-dir)
        # and the backup-coordination freshness row; restic-app-dumps mirrors
        # the same directory into the dedup repo.
        backup = {
          enable = true;
          directory = "/mnt/pool/backups/crush-daily";
          retention = 7;
        };
      };

      # bank-sync — Wise bank transaction sync + read-only dashboard.
      # Options (addr/dataDir/wiseApiKeyFile/...) come from the upstream flake
      # module; SystemNix defaults (pool dataDir, sops env, localhost bind)
      # are set in modules/nixos/services/bank-sync.nix.
      #
      # Re-enabled 2026-08-18: the AES encryption_key now exists in
      # platforms/nixos/secrets/bank-sync-encryption.yaml (sops-encrypted to
      # the host age PUBLIC key — creatable without root, unlike
      # bank-sync.yaml which holds the real Wise token and needs the host
      # private key to modify). The unit also carries an ExecStartPre
      # mkSecretCheck guard that fails loudly if the rendered template ever
      # lacks a non-empty key line (silent-unencrypted-downgrade protection).
      # Local-only files (gitignored secrets dir): back up both yamls — if
      # evo-x2 dies, its host key dies with it and the events stay encrypted.
      bank-sync = {
        enable = true;
        # Weekly statement/receipt archival into paperless. Zero-secret
        # go-live 2026-10-01: the DRF token is runtime-minted (idempotent
        # drf_create_token, tmpfs-only) by bank-sync-paperless-token — no
        # paste-into-sops step, so enabling is safe (the old enable-gating
        # existed only to block 401s from a PLACEHOLDER sops token).
        paperlessArchive.enable = true;
        # 2026-12-19: archive each Wise transfer's SWIFT MT103 proof of
        # payment (plain text) beside its receipt. Valid only with a
        # bank-sync input at or past a21431cc, which carries the flag:
        # the lock moves in the same change as this line.
        paperlessArchive.proofs = true;
      };

      # tq agent pool — go-taskqueue dogfood (ROUND8 plan): harvests
      # TODO_LIST.md items from CV/SystemNix/go-taskqueue and runs headless
      # crush agents (model pinned per-repo by the tq-bootstrap oneshot's
      # .crushrc managed block). House defaults (pool journal on the HDD
      # pool, budget 30/day, Caddy tq.<domain> dashboard) live in
      # modules/nixos/services/tq-agent-pool.nix. Cutover runbook for the
      # manually-run round-9 pool: docs/services/tq.md.
      tq-agent-pool = {
        enable = true;
      };

      # mr-sync dashboard — read-only repo-portfolio web UI at
      # mr-sync.<domain> (mr-sync dashboard, the CLI's web surface; the CLI
      # itself rides PATH via mkLarsPackages). Reads the live ~/.mrconfig +
      # ~/.config/mr-sync/config.json and walks ~/projects + ~/forks read-only
      # as the primary user. GITHUB_TOKEN placeholder until a PAT is pasted
      # (dashboard degrades to .mrconfig-only data — runbook:
      # docs/services/mr-sync.md).
      mr-sync-dashboard = {
        enable = true;
      };

      # Federated go-health hub — health.home.lan. health-hub merges every
      # service's existing go-health endpoint into one dashboard (one card
      # per remote, name/check keys, name/reachable FAIL row when a remote
      # is dark). Remotes = ALL of the fleet's go-health speakers, swept
      # live over every registry port 2026-11-02 (the 2026-09-22 "only CV"
      # inventory went stale as services adopted go-health v0.8.x): most
      # serve the rich document on /health; pma and dnsblockd on /readyz.
      # The module's health-dashboard-rediscover timer re-sweeps daily and
      # fails loudly when a NEW speaker is not in this list — a remote joins
      # by adopting go-health, and the sweep catches the adoption (runbook:
      # docs/services/health-dashboard.md).
      health-dashboard = {
        enable = true;
        remotes = [
          "cv=http://127.0.0.1:${toString ports.cv}/health"
          "discordsync=http://127.0.0.1:${toString ports.discordsync-api}/health"
          "renamer=http://127.0.0.1:${toString ports.file-and-image-renamer-health}/health"
          "renamer-watcher=http://127.0.0.1:${toString ports.file-and-image-renamer-watcher}/health"
          "tq=http://127.0.0.1:${toString ports.tq}/health"
          "pma=http://127.0.0.1:${toString ports.pma-health}/readyz"
          "dnsblockd=http://127.0.0.1:${toString ports.dns-blocker-stats}/readyz"
          # Adopted go-health after the 2026-11-02 sweep; the daily
          # rediscover unit named both every run until they were listed
          # (2026-11-25 11:21 journal). A `warn` remote does not trip the
          # aggregate /readyz (docs/services/health-dashboard.md).
          "indexer-web=http://127.0.0.1:${toString ports.indexer-web}/readyz"
          "timesheets=http://127.0.0.1:${toString ports.timesheets}/health"
          # nsfw EXCLUDED 2026-11-19 (down-by-design): the classifier is
          # disabled on this host (owner decree), so federating it made the
          # aggregate /readyz a PERMANENT 503 — a red pager nobody reads,
          # which defeats the aggregate's purpose (the 2026-11-17 smoke
          # triage). Exclusion is self-healing: the daily rediscover sweep
          # probes 8104 unconditionally (gatus-coverage exemption) and fails
          # the unit with the exact remotes line to re-add when the
          # classifier re-enables — positive evidence, no silent absence.
          # cvagent stays federated: its reachable flap is a REAL defect
          # owned by the cvagent fix-wave row, not a baseline.
          "cvagent=http://127.0.0.1:${toString ports.cvagent-dashboard}/health"
          # lead-engine `serve` answers the go-health document on /readyz
          # (200 only while its journal copy is current).
          "lead-engine=http://127.0.0.1:${toString ports.lead-engine-web}/readyz"
          # stargazer-log answers the go-health document on /health (the
          # rich page) and on /healthz, /readyz, /startupz (its JSON).
          "stargazer-log=http://127.0.0.1:${toString ports.stargazer-log}/health"
        ];
      };

      # GeoMetrikks — reverse-proxy access-log geo analytics at geo.<domain>
      # (tails every Caddy per-vhost JSON access log, geolocates requests via
      # MaxMind GeoLite2, live world map + searchable log DB on TimescaleDB).
      # MaxMind/CARTO keys ship EMPTY (geo-degraded + keyless tiles) until a
      # free MaxMind account exists — runbook: docs/services/geometrikks.md.
      # Since 2026-10-16 also ingests the PBX's Hetzner WEB traffic: a 1-min
      # offset-delta ssh pull of the PBX nginx geometrikks_json access log
      # (plan: docs/planning/2026-10-16_02-38_pbx-traffic-into-geometrikks.md)
      # — pull-based like the backup kit (the PBX holds no credentials for
      # this host); SIP/mail/NetBird planes stay CrowdSec territory.
      geometrikks = {
        enable = true;
        extraLogFiles = [
          {
            path = "/var/lib/geometrikks-remote-logs/pbx.log";
            format = "geometrikks-json";
            hostName = "pbx";
          }
        ];
        logPulls = [
          {
            name = "pbx";
            sshTarget = "root@pbx.artmann.tech";
            remotePath = "/var/log/nginx/geometrikks.log";
            # The PBX authorizes lars@evo-x2's key (pbx-backup-pull pattern);
            # /root/.ssh here carries no private key, so root auth never
            # worked (0 successful runs 2026-10-16 to 10-17).
            user = "lars";
          }
        ];
        # Pin the pbx source's map home to Helsinki (Hetzner hel1) —
        # auto-detection would resolve a shipped source to THIS host's
        # public-IP location and overlap both beacons.
        mapHomeLocations.pbx = [
          60.17
          24.94
        ];
      };

      # indexer-web — event-sourced docs index WebUI at index.<domain>
      # (github:LarsArtmann/index). Scans ~/projects daily + on start,
      # serves the fleet docs table / per-project views; admin routes
      # behind a machine-local API key. Runbook: docs/services/
      # indexer-web.md.
      indexer-web = {
        enable = true;
      };

      # Architecture Catalog — federated EventCatalog hub at
      # catalog.<domain> (static Layer 2 vHost over /var/lib/
      # architecture-catalog/current). The eventcatalog-hub CI (Forgejo
      # native:host runner) builds the union-merged catalog from every
      # source repo's mirror and publishes the `dist` branch to
      # lars/eventcatalog-hub-dist (dedicated repo — the hub repo itself is
      # a read-only GitHub pull-mirror that rejects pushes, run-38 lesson
      # 2026-10-11); this unit pulls it hourly (atomic generation swap).
      # Sync token ships PLACEHOLDER until the serving-side token is
      # sops-pasted (runbook step 3) — the Gatus checks stay red as the
      # standing not-live-yet signal.
      # Runbook: docs/services/architecture-catalog.md.
      architecture-catalog = {
        enable = true;
        repo = "lars/eventcatalog-hub-dist";
      };

      # Platform-inventory producer leg (2026-10-17 owner directive):
      # HOURLY regeneration of the hub's committed inventory.json from this
      # repo's registry (services.catalog ∪ services.integration, all real
      # hosts). The hub's auto-commit daemon commits the rewrite; the owner
      # push carries it into CI. No port, no daemon — one niced oneshot +
      # timer. Runbook: docs/services/architecture-catalog.md.
      catalog-inventory-sync = {
        enable = true;
      };

      # Knowledge Graph — static web view of github:LarsArtmann/knowledge-graph
      # at knowledge.<domain>: a Nix store path (dotgen + Observable Framework
      # built from the locked flake rev) served by Caddy file_server behind
      # Layer 2. No daemon, port or state; content moves only with push →
      # lock float → deploy. Puts the dotgen/search CLIs on PATH as well.
      # Runbook: docs/services/knowledge-graph.md.
      knowledge-graph = {
        enable = true;
      };

      # Nightly GoBD backup of the journal accounting kernel's books
      # (~/books). The timer is the deployment-owned piece the journal
      # repo's month-end runbook assigns to NixOS; everything else about
      # journal is an interactive CLI (no daemon, no port). Append-only
      # VACUUM INTO + doctor verify. Runbook: docs/services/journal.md.
      journal-backup = {
        enable = true;
      };

      # Hauptbuch web dashboard (journal serve) — loopback 8484 behind the
      # protected registry vHost journal.home.lan (owner g-2 answer
      # 2026-10-26). Runbook: docs/services/journal.md.
      journal-serve = {
        enable = true;
      };

      # Receipts documents plan T07/T08 (2026-12-22): the daily documents
      # pipeline against the books, enabled after two green rehearsals on a
      # copy (journal 796e5d1 and 72c8a00). It needs a journal input at or
      # past 796e5d1: that boot reconciles a planned table which predates a
      # declared field before anything is written. Runbook:
      # docs/services/journal.md.
      journal-documents = {
        enable = true;
      };

      # Real-time mesh ingress (ADR-0009): bank-sync publishes each sync
      # cycle's transactions.v1 envelopes onto NATS JetStream and the
      # journal kernel ingests them through the same import path the file
      # drop uses. No timer, no staging directory, no shell glue — reconcile
      # follows a quiet window, booking judgment stays human (tier-3
      # Exceptions queue). This unit also brings up the local JetStream
      # broker. Runbook: docs/services/journal.md.
      journal-mesh = {
        enable = true;
      };

      # Break-glass file pipeline, now DISABLED by default: the 15-min
      # export → staging → import timer is the fallback when the broker is
      # down or a replay from files is wanted. Enabling it alongside
      # journal-mesh is safe (both paths are idempotent) but doubles the
      # work, so it stays an explicit opt-in.
      journal-import = {
        enable = false;
      };

      # Timesheet API server (timesheet serve) — event-sourced timesheet
      # store in ~/timesheets, loopback 8109 behind the protected registry
      # vHost timesheets.home.lan (journal-serve posture: billing data, no
      # app auth). Runbook: docs/services/timesheets.md.
      timesheets = {
        enable = true;
      };

      # Invoice dashboard (invoices dashboard) — invoice SQLite store +
      # production config.yaml of record in ~/invoices, loopback 8110 by
      # upstream design behind the protected registry vHost
      # invoices.home.lan. Runbook: docs/services/invoices-dashboard.md.
      invoices-dashboard = {
        enable = true;
      };

      # Google Cloud Inventory: metadata-only GCP inventory scanner + web
      # dashboard (upstream github:LarsArtmann/Google-Cloud-Inventory). The
      # dashboard serves on loopback 8136 behind the protected registry vHost
      # inventory.home.lan; the daily scan timer runs as the primary user with
      # its gcloud credentials. Runbook:
      # docs/services/google-cloud-inventory.md.
      google-cloud-inventory = {
        enable = true;
      };

      # bn web dashboard (business-networking): the read-only page over
      # the owner's contacts and prospects CSVs in ~/projects/business-
      # networking, loopback behind the protected registry vHost bn.<domain>,
      # restarted by a path unit when one of the two files changes.
      # Runbook: docs/services/business-networking.md.
      business-networking = {
        enable = true;
      };

      # Reports web app (reports-system server, github:LarsArtmann/testing).
      # Passkey-first identity (WebAuthn) with a native Pocket ID button
      # beside it (public PKCE client). Loopback 8113 behind the protected
      # registry vHost reports.home.lan. Registration is bootstrap: the
      # first account becomes the administrator, then registration closes.
      # Runbook: docs/services/reports-system.md.
      reports-system = {
        enable = true;
      };

      # Storbi — inventory web app (items, stock, orders, packages). Go
      # HTTP API + Templ/HTMX pages over SQLite in /var/lib/storbi, no app
      # auth: loopback 8494 behind the protected registry vHost
      # storbi.home.lan (journal-serve posture). Runbook:
      # docs/services/storbi.md.
      storbi = {
        enable = true;
      };

      # Lead engine: read-only web UI over the sales-lead journal
      # (~/.local/share/lead-engine/leads.db, adopted in place as the
      # primary user). Go, no app auth: loopback 8126 behind the
      # protected registry vHost lead-engine.home.lan. Runbook:
      # docs/services/lead-engine.md.
      lead-engine = {
        enable = true;
      };

      # Overview — local project dashboard (discovers git repos, shows stats/activity)
      overview = {
        enable = true;
        port = ports.overview;
        searchPaths = [ "/home/${config.users.primaryUser}/projects" ];
        logLevel = "info";
        # Daemon architecture: overview delegates all discovery to the
        # project-discovery daemon over the unix socket. It never touches the
        # filesystem directly, so it runs fully unprivileged (no "users" group)
        # and needs only modest memory (~250MB steady state — the daemon pays
        # the 7GB discovery spike, not overview).
        daemonSocket = "unix:///run/project-discovery/daemon.sock";
        # Compliance + code-risk integrations (enabled 2026-11-26). The
        # wrapper module (modules/nixos/services/overview.nix) owns the
        # BuildFlow evidence leg and keys it off exactly this value: the
        # evidence timer writes that exact file: path (the unprivileged
        # service cannot read BuildFlow's state DB).
        complianceSource = "file:/var/lib/overview-evidence/compliance.json";
        # Hotspot code-risk precomputation is OFF (owner ruling 2026-12-10:
        # "I do not need overview to pre compute go-hotspot data, basically
        # at all"). Upstream fired one ~16.5 GiB go-hotspot fleet pass per
        # 5-minute discovery commit: 29.42 TiB read in 7.3 days, 40 % of
        # all disk reads on this boot (2026-12-09 census), while nobody
        # requested /risk since 2026-12-03. Empty and "off" are equivalent
        # upstream (module.nix:180-187); empty additionally renders no
        # OVERVIEW_HOTSPOT_* env keys at all. The dashboard itself stays.
        hotspotSource = "";
        # Dashboard-only memory: no per-repo git walks since the flip above.
        memoryMax = "2G";
      };

      # Standalone discovery daemon — owns /run/project-discovery/daemon.sock.
      # Flipped from PMA's co-located embedded daemon (2026-09-07): the socket
      # now survives PMA restarts, and PMA's 8G cgroup no longer pays the
      # discovery spike. Cache TTL 24h matches the PMA-era daemon (the watcher
      # + background refresh keep entries fresh; the TTL is only the ceiling).
      # Socket 0666 preserves the PMA-era access model until consumer users
      # are group-managed (then tighten to 0660).
      project-discovery-daemon = {
        enable = true;
        searchPaths = [ "/home/${config.users.primaryUser}/projects" ];
        cacheTTL = "24h";
        socketMode = "0666";
        extraEnvironment = {
          PROJECT_DISCOVERY_REFRESH_INTERVAL = "60s";
        };
        # Admin WebUI bridge (loopback :8765 from lib/ports.nix): dashboard
        # + gatus's HTTP window into daemon health. Runbook:
        # docs/services/project-discovery-daemon.md
        admin.enable = true;
      };

      # Minecraft server (local network only, whitelisted)
      minecraft = {
        enable = false;
        whitelist = {
          LartyHD = "8c9ec1ab-f64f-4003-9110-f98a1f0d7f47";
        };
        client = {
          enable = true;
          fov = 100;
          guiScale = 4;
          gamma = 1.0;
          sound = {
            master = 60;
            music = 50;
            noteBlocks = 75;
            weather = 30;
            hostile = 60;
            ambient = 60;
            voice = 60;
          };
        };
      };

      # Monitor365 unified agent — system + desktop collectors
      # RE-ENABLED 2026-10-18 (owner decision): the 2026-08-12 (a941f88d)
      # disable — private wireguard-collector git dep unfetchable in-sandbox
      # ("could not read Username") — is obsolete: upstream restructured to
      # the preparedSrc pattern (collector-utils family fetched as flake
      # inputs OUTSIDE the sandbox, path deps rewritten in-tree), locked
      # here since 2026-10-16 (d2c77df8c).
      monitor365 = {
        enable = true;
        settings.collectors = {
          # Data-governance cadence set (2026-10-23, owner IO/s directive:
          # "the right kind of data in the right intervals" beats retention
          # windows): upstream types.rs treats interval_seconds null/0 as
          # REALTIME mode, and the module defaults leave several pollers
          # unbounded. Explicit intervals below bound the unbounded ones;
          # collectors already rendering sane module defaults (system_info
          # 60s, screenshots 300s, camera 3600s) are left untouched. The
          # server-side tenant daily event cap is the IO/s governor
          # (upstream default 10k/day; lifted to 1B for the 2026-10-18..21
          # backlog drain) — RESTORE it before any agent restart
          # (recommendation 250k/day; owner sets it via admin API, never
          # agent-side). A cap with chatty collectors buffers agent-side
          # (the 113-day/597M backlog mechanism) — this cadence set is
          # what makes the cap safe. Upload batching already renders
          # correctly ([cloud] sync_interval_seconds=60, verified in the
          # live TOML) and is deliberately NOT re-pinned here.
          # Headless collectors
          network = {
            enabled = lib.mkDefault true;
            interval_seconds = lib.mkDefault 300;
          };
          battery = {
            enabled = lib.mkDefault true;
            interval_seconds = lib.mkDefault 300;
          };
          system_info.enabled = lib.mkDefault true;
          # process: kept (core dashboard feature) but SAMPLED — 5s scan
          # bounds the per-start/exit event stream (cmdline+environ rows);
          # processes that start AND exit within one scan vanish unseen,
          # an accepted trade (volume over completeness for short-lived
          # build helpers). This is sampling, NOT debouncing.
          process = {
            enabled = lib.mkDefault true;
            interval_seconds = lib.mkDefault 5;
          };
          location = {
            enabled = lib.mkDefault true;
            interval_seconds = lib.mkDefault 900;
          };
          # fs_event (2026-10-23): watch_paths is EMPTY — the notify
          # watcher registers zero inodes and the collector emits ZERO
          # events today (verified from upstream source: interval is
          # only the channel-DRAIN cadence, not a debounce). The 60s
          # interval is future-proofing: at the 1s module default a
          # busy watched tree would flood (and the 100-slot bridge
          # channel drops mid-burst anyway — pick paths deliberately
          # before relying on this collector).
          fs_event = {
            enabled = lib.mkDefault true;
            interval_seconds = lib.mkDefault 60;
            watch_paths = lib.mkDefault [ "~/Documents" ];
          };
          # ON (owner decision 2026-11-28: every collector runs). History,
          # verified 2026-11-28: this line was OFF since 2026-07-04 because
          # the agent aborted with "Cannot start a runtime from within a
          # runtime" (the Linux provider called zbus's blocking API on a
          # tokio worker). Even with the panic gone the collector stayed
          # dark: it asked BlueZ for the wrong reply signature, swallowed
          # the error and fell back to a sysfs scan that found nothing.
          # Both are fixed upstream in the 2026-11-28 Bluetooth commits;
          # the pin must include them (check `git log` of the monitor365
          # input for "Bluetooth scan"). Live proof after a deploy: the
          # journal shows "BluetoothCollector initialized devices_found=3"
          # and no per-cycle errors.
          bluetooth.enabled = lib.mkDefault true;
          # Desktop collectors (skip gracefully if no graphical session)
          screenshots.enabled = lib.mkDefault true;
          camera = {
            enabled = lib.mkDefault true;
            interval_seconds = lib.mkDefault 3600; # 1h minimum enforced by validation
          };
          # ON again (owner decision 2026-11-28: every collector runs). These
          # are REALTIME per-event streams (~10-100 ev/s while active) that
          # led the 61 events/sec average behind the 597M-event backlog; the
          # server-side tenant daily cap is what bounds them now.
          # keystrokes.capture_content defaults to true: the typed
          # characters themselves are recorded.
          keystrokes.enabled = lib.mkDefault true;
          mouse.enabled = lib.mkDefault true;
          # clipboard/notifications/afk_status: realtime BY DECISION —
          # event-driven, human-paced (tens of events/day), so the event
          # itself IS the right granularity; forcing intervals here would
          # only add latency. app_usage: broken upstream (gen_app Binder
          # Error every 5 min; row queued) — left enabled, cadence moot
          # until the fix.
          clipboard.enabled = lib.mkDefault true;
          notifications.enabled = lib.mkDefault true;
          app_usage.enabled = lib.mkDefault true;
          afk_status.enabled = lib.mkDefault true;
          # Microphone monitoring (2026-11-21, owner directive: "mic-monitor
          # installed on evo-x2, audio on the HDD pool"). Two collectors:
          # mic_monitor = the extracted LarsArtmann/mic-monitor change-
          # detection engine (RecordingStarted/Stopped per (device, process,
          # pid) via pactl; an optional 5s μ-law snippet rides every
          # RecordingStarted — capture_snippets). All recorded audio is
          # OWNER-private telemetry, never leaves this host's monitor365
          # stack. audio_stream = periodic ambient mic capture (parecord from
          # the default source, 10s every 5 min, captures below -60 dBFS RMS
          # skipped as silence). Both need the graphical session (pactl/
          # parecord against the displayUser's pipewire-pulse socket;
          # headless = probe-once skip, the graphical-restart path unit
          # re-arms them at login). Event lifecycle: DuckDB 100d hot window
          # -> hourly Parquet archival at 90d (audio payload included) ->
          # /mnt/pool/services/monitor365/archives (BindPaths wiring in
          # monitor365.nix) — the pool copy is the durable one, the DuckDB
          # rows age out. Volume at these settings (computed 2026-11-26,
          # not measured): audio_stream is 288 events a day of ~100 KB
          # base64, 17-30 MB/day, because room noise here (-53 to -55 dBFS
          # RMS) sits above the -60 dBFS silence threshold; a snippet adds
          # ~50 KB per microphone recording that starts.
          #
          # capture_snippets rides ONLY microphone recordings: the fixed
          # engine (mic-monitor >= ad248b3) records microphone sources and
          # names the process and the source of each recording; a sink
          # monitor (DankMaterialShell's visualizer cava tapping the HDMI
          # output, 60 stream starts on 2026-11-25 alone) is reported as an
          # event without a snippet, and a failed capture is an error, not a
          # silent "no data".
          mic_monitor = {
            enabled = lib.mkDefault true;
            interval_seconds = lib.mkDefault 10;
            capture_snippets = lib.mkDefault true;
            snippet_duration_seconds = lib.mkDefault 5;
          };
          audio_stream = {
            enabled = lib.mkDefault true;
            interval_seconds = lib.mkDefault 300;
            capture_duration_seconds = lib.mkDefault 10;
          };
        };
      };

      # storage-collector — long-term filesystem capacity tracking (JSONL).
      # Independent storage-trend data source alongside monitor365: tracks
      # /, /data, /mnt/pool, /tmp, ... every cycle,
      # rotating JSONL under /var/lib/storage-collector (~60 MiB bounded),
      # threshold events at 85 % with 80 % re-arm hysteresis.
      storage-collector = {
        enable = true;
        # Explicit package pin: the upstream module default resolves
        # `self.packages.${pkgs.system}` — the deprecated pkgs.system alias —
        # and emits the renamed warning on every evo-x2 eval once forced.
        package = inputs.storage-collector.packages.${pkgs.stdenv.hostPlatform.system}.default;
      };

      # crush-events — StopFailure/PermissionResult telemetry (2026-10-29
      # crush-0990 plan T16): collects the crush-config observe hooks'
      # ~/.local/state/crush/*.jsonl into textfile metrics + a gatus
      # freshness canary; the SigNoz rule lives in _signoz-alerts.nix.
      # No port/vHost — metrics-only, not web-facing.
      crush-events.enable = true;

      # supplements-weekly-print — auto-print the current ISO week's
      # supplement-stack sheet every Monday 00:00 (tracking-papers
      # print-safe pipeline; decision long-form in that repo's
      # docs/decisions.md). Dry-run-validates before ink, verifies
      # completion, alerts Discord on failure. Not web-facing: no port,
      # no vHost, no tile. Runbook: docs/services/supplements-weekly-print.md
      supplements-weekly-print.enable = true;

      # tracking-papers-web — print-log history + gallery viewer (Go HTTP
      # server, loopback 127.0.0.1:8118 behind the plain vHost
      # tracking-papers.home.lan). The dashboard (/) renders the print-log
      # ledger; /gallery lists every tracker; static /sheets/ serves
      # generated PDFs/HTML. The print-log SQLite DB under
      # ~/.local/share/print-log/ is read-write so CLI and daemon share one
      # store. Runbook: modules/nixos/services/tracking-papers-web.md
      tracking-papers-web.enable = true;

      # Monitor365 server (dashboard + API) runs on the same machine.
      # RE-ENABLED 2026-10-18 with the agent — same preparedSrc unblock.
      monitor365-server = {
        enable = true;
        # DuckDB is the sole store on local-only BTRFS (#1 data-loss risk).
        # Local nightly backup is the prerequisite for any future offsite sync.
        backup = {
          enable = lib.mkDefault true;
          schedule = lib.mkDefault "*-*-* 03:00:00";
          # 7→2 (2026-10-27 storage audit F2 + plan S4): seven nightly reflink
          # copies of a 33-36G DuckDB hoard ~190G logical on the FULL QLC
          # root. btrfs-du (S10): the tree is only 6.4G exclusive — extra
          # generations beyond 2 buy rollback depth at the cost of the
          # fullest filesystem on the box. The off-NVMe copy is the pool
          # interim leg (S5); the post-migration retention design (S8)
          # replaces file copies with btrfs snapshots.
          keep = lib.mkDefault 2;
        };
        bootstrap = {
          tenantName = lib.mkDefault "LarsArtmann";
          adminEmail = lib.mkDefault "lars@larsartmann.cloud";
        };
        sso.enable = lib.mkDefault true;
      };

      # USB SSD build cache (/mnt/buildcache) — keeps Go/npm/pnpm/pip build
      # churn off the QLC NVMe (root cause of the 2026-08-12 SLC exhaustion
      # crashes). Rust churn now lives on its own SSD (rust-cache below).
      # Migration: nix run .#migrate-buildcache (see module docs).
      buildcache = {
        enable = true;
        # Weekly GC: npm/pnpm prune + go clean -cache guard at >=90% (go-build
        # is unbounded — gopls mtime refresh defeats Go's native 5-day LRU
        # trim). See buildcache.nix + planning doc
        # docs/planning/2026-08-15_21-23_SMART-BUILDCACHE-OVERHAUL.md.
        gc.enable = true;
      };

      # Dedicated Rust cache SSD (/mnt/rust-cache) — the second SanDisk
      # SDSSDA240G, giving Rust's target/ + sccache + CARGO_HOME their own
      # btrfs (zstd:1) filesystem so Go/JS/Python caches keep headroom on
      # /mnt/buildcache and Rust's write pressure is off that disk. Supersedes
      # the 2026-09-22 two-SanDisk btrfs merge (2026-10-06 user direction).
      # Migration: nix run .#migrate-rust-cache (see module docs).
      rust-cache = {
        enable = true;
        gc.enable = true;
      };

      # Boot resilience for smartd: after a crash/wedge the USB DAS can
      # re-enumerate with the kernel's removable flag set — smartd then exits
      # status 16 ("no Directive -d removable") and ALL pool-disk SMART
      # monitoring is silently gone (live incident, boot 2026-08-18 06:57;
      # flags were back to 0 within hours). smartmontools 7.5 rejects
      # '-d sat,removable' as an unsupported type, so the fix is retry-based:
      # restart on failure with a 2-min delay until enumeration settles.
      # All four USB-DAS disks carry "-d sat -d removable": smartd exits 16
      # (fatal registration error, NO disk monitored at all — including the
      # NVMe) when a configured device is absent without the removable
      # directive (2026-08-22: DAS offline → smartd dead for the whole boot).
      # Verified against smartmontools 7.5: "-d sat,removable" is INVALID;
      # only the separate second "-d removable" token tolerates absence.
      smartd = {
        enable = true;
        autodetect = false;
        devices = [
          # Internal NVMe by-id: kernel nvmeXn1 enumeration SHIFTS when drives
          # are added/removed (2026-08-31: the new Samsung took nvme0, moving
          # the Lexar system disk to nvme1 — the hardcoded /dev/nvme0n1 then
          # silently monitored the WRONG disk). by-id is slot-independent.
          {
            device = "/dev/disk/by-id/nvme-Lexar_SSD_NQ790_2TB_QBC838R010854P220C";
          }
          {
            device = "/dev/disk/by-id/nvme-Samsung_SSD_970_EVO_Plus_1TB_S4EWNX0RA01856V";
          }
          # Toshiba MG08ACA16TE 16TB pool members (mirrored BTRFS at
          # /mnt/pool, created 2026-08-16 from the dead private-cloud box).
          # Same USB DAS bridge class as the SanDisks: -d sat is required.
          {
            device = "/dev/disk/by-id/ata-TOSHIBA_MG08ACA16TE_72U0A005FWTG";
            options = "-d sat -d removable";
          }
          {
            device = "/dev/disk/by-id/ata-TOSHIBA_MG08ACA16TE_72U0A0ZUFWTG";
            options = "-d sat -d removable";
          }
          # USB-attached SanDisk SDSSDA240G SSDs. by-id (ata- serial form) is
          # stable across sdb/sdc letter swaps between the two enclosures;
          # -d sat is required — the USB bridge hides the ATA identity at the
          # plain SCSI layer. SSD 1 = build cache (services.buildcache),
          # SSD 2 = Rust cache (services.rust-cache).
          {
            device = "/dev/disk/by-id/ata-SanDisk_SDSSDA240G_174444471311";
            options = "-d sat -d removable";
          }
          {
            device = "/dev/disk/by-id/ata-SanDisk_SDSSDA240G_174244451713";
            options = "-d sat -d removable";
          }
        ];
        defaults.monitored = "-a -o on -s (S/../.././02|L/../../6/03)";
      };

      # smartd liveness monitoring (system-health collector): smartd has no
      # HTTP surface, so its daemon-death class (the 2026-08-18 exit-16
      # silent-death: DAS re-enumeration killed smartd for the WHOLE boot
      # while every pool-disk SMART alert silently vanished) is only
      # observable as unit state. The Gatus "Smartd Disk Monitoring" check
      # (gatus-config.nix) consumes the emitted state metrics.
      system-health.extraMonitoredServices = [ "smartd" ];

      # DAS pool replug self-heal: zombie reaper + remount + failed-service
      # restart + real-IO metrics (the /mnt/pool analogue of
      # buildcache-usb-recovery; udev-keyed to the two Toshiba serials).
      pool-recovery.enable = true;

      # SMART metrics for the pool members (temp, media counters, G-Sense/
      # Disk_Shift deltas via state file) — closes the "dying drive alerts
      # nowhere remote" gap (smartd's only remote channel rides the mail
      # relay). Gatus "Pool Drives *" checks + the pool-storage SigNoz
      # dashboard consume these.
      pool-smart-metrics.enable = true;

      # Boot-duration metrics (systemd-analyze phases → textfile): every
      # reboot becomes a free verification boot for the 2026-10-12 boot-path
      # fixes; watchdog-reset classification + userspace regression paging
      # ride the same sample (Gatus "Boot *" checks).
      boot-metrics.enable = true;

      # USB flap-counter metrics (kernel disconnect events → textfile): makes
      # the DAS link-churn RATE observable (2026-08-16 storm, 2026-08-22
      # JMS567 wedge class) so enclosure/hardware fixes get a before/after
      # signal (Gatus "USB Flap Rate" check).
      usb-flap-metrics.enable = true;

      # Mail-relay transport VERDICTS (postfix relay-hop journal → textfile):
      # the 2026-11-11 Resend outage class — every outbound application
      # mail bounced at the relay (550 domain not verified) for hours
      # while the pipeline read success at the client 250 hop. Sibling of
      # services.mail-relay's queue/credential collector (different prom
      # file + unit). Pages via SigNoz "Outbound Mail Bounced at Relay".
      mail-relay-verdicts.enable = true;
      # Pocket ID mail SEND failures (2026-12-26): Pocket ID sends straight
      # to Resend on :465, outside the relay, so the bounce rule never sees
      # its failures (2026-08-18 to 09-06: broken, zero alerts). Pages via
      # SigNoz "Pocket ID Mail Send Failed"; Gatus "Pocket ID Mail".
      pocket-id-mail-failures.enable = true;

      # Scoped polkit rule (freeze-7 diagnosing-agent class): members of
      # wheel may stop/start/restart the allowlisted storm/convergence units
      # without interactive auth — during a live freeze event an agent shell
      # cannot answer polkit's password prompt, so `systemctl stop` on a
      # storm unit was impossible from the loop that needed it most. The
      # allowlist IS the blast radius; everything else keeps auth_admin.
      agent-unit-control.enable = true;

      # Cross-service backup health monitoring. Checks all backup dirs for
      # freshness and writes Prometheus metrics. Gatus alerts on Discord
      # when any backup is stale (>25h). Schedules are staggered to avoid
      # IO spikes: Immich ~01:00, Kith CRM 03:40, Monitor365 03:00.
      backup-coordination = {
        enable = true;
        # All backup freshness rows moved to their owning modules
        # (services.integration.<name>.backup): immich, paperless, forgejo,
        # pocket-id (2026-09-15), and earlier monitor365, cv, inboxclean,
        # crm (twenty's row died with the module, 2026-10-08).
      };

      # Restic dedup repo on the pool for the app-dump backups (T17):
      # mirrors the per-service dump dirs into one chunk-dedup repo with
      # bounded retention (forgejo zips share ~0 extents across nights).
      restic-app-dumps.enable = true;

      # Pull-side PBX backup leg (pbx.artmann.tech → pool, every 6h;
      # runbook docs/services/pbx-backup-pull.md). Freshness rides
      # backup-coordination via the module's integration entry.
      # Persistent=true: the FIRST pull fires immediately on the deploy
      # that enables this (the timer has never run before).
      pbx-backup-pull.enable = true;

      # Offsite Borg leg to the Hetzner StorageBox (3rd copy for 3-2-1).
      # LIVE as of the 2026-11-03 go-live: u453585@u453585.your-storagebox.de
      # (BX11 1 TB, HEL1). Checklist + runbook:
      # docs/services/offsite-borg.md.
      offsite-borg.enable = true;

      # SSH server with hardening (from nix-ssh-config)
      ssh-server = {
        enable = true;
        # forgejo: git-over-SSH (2026-10-16, G2 pilot). The forgejo user's
        # authorized_keys carry forced `forgejo serv key-N` commands — no
        # shell, no port-forwarding — so allowing the user here exposes
        # exactly the git transport, nothing else. Without this, every
        # forgejo SSH push died "Permission denied" at sshd's AllowUsers
        # gate (live-verified 2026-10-16).
        allowUsers = [
          config.users.primaryUser
          "forgejo"
        ];
        passwordAuthentication = false;
        allowRootLogin = false;
        authorizedKeys = [ nix-ssh-config.sshKeys.lars ];
      };

      # Declarative Forgejo repository mirroring — COLLAPSED 2026-10-02:
      # redundant since the 2026-09-18 general sync (now org-inclusive) covers
      # every owned repo every 6h; module kept for potential future use.
      forgejo-repos = {
        enable = false;
        repos = [
          "git@github.com:LarsArtmann/dnsblockd.git"
          "git@github.com:LarsArtmann/BuildFlow.git"
        ];
        autoSync = true;
      };

      # Auto-commit daemon: watches ~/projects, AI-generates commit messages via MiniMax.
      # Also co-locates the project-discovery daemon (shared by overview and other
      # consumers) — the daemon amortizes the ~7GB discovery spike across all
      # consumers instead of each paying it independently. 8G covers the measured
      # peak with headroom; steady state is ~250MB.
      #
      # gitIdentity: defense-in-depth against the Unknown Author regression.
      # Bakes the operator's identity into the daemon's env so it never has to
      # fall back to git config — even during HM activation races, when
      # ~/.config/git/config hasn't been symlinked yet, or after a fresh
      # user-dir reset. Resolution precedence (matches `git commit`):
      #   1. GIT_AUTHOR_* / GIT_COMMITTER_* env vars (set below)
      #   2. `git config user.{name,email}` (local > global > system)
      #   3. Error — getAuthorSignature fails loud instead of silent fallback
      # See modules/nixos/services/projects-management-automation.nix for the
      # env wiring; see go-commit pkg/commit/git/gogit.go for the resolver.
      # Resumes the auto-commit daemon (disabled 2026-08-12, tracked in
      # docs/todo/upstream.md — "PMA daemon: stop committing broken flake.lock").
      # The 4-layer tarball regression defense is deployed
      # (CHANGELOG.md:2026-08-12 — registry override + tarball guard +
      # nix flake lock hygiene + scoped `nix flake update`); the
      # discovery daemon still runs (Overview, Gatus, etc. depend on it).
      # fastflowlm (the local NPU LLM for commit-message generation via the
      # OpenAI provider chain; go-commit 22f0e4c+ reads OPENAI_BASE_URL +
      # OPENAI_MODEL from env) was DISABLED 2026-11-05. The env in the PMA
      # module still points at 127.0.0.1:52625/v1 (now dead): go-commit
      # falls back to heuristic commit messages (proven through every
      # guard-sacrifice dark window). Re-point at a live LLM before
      # re-enabling AI-generated commit messages.
      projects-management-automation = {
        enable = true;
        mode = "active"; # git auto-commit ENABLED — discovery daemon co-located
        paths = [ "/home/${config.users.primaryUser}/projects" ];
        excludePaths = [
          "/home/${config.users.primaryUser}/projects/forks"
          "/home/${config.users.primaryUser}/projects/archived"
        ];
        autoPush = false;
        debounceSeconds = 60;
        minCommitIntervalSeconds = 120;
        # Flipped 2026-09-07: the standalone project-discovery-daemon service
        # above owns the socket now. PMA must NOT bind it too (bind conflict
        # → start-limit) and no longer pays the discovery memory spike.
        enableDiscoveryDaemon = false;
        memoryMax = "8G";
        goMemLimit = "6GiB";
        # 6h integrity purge: the watcher + 60s background refresh keep the
        # cache precise; an hourly full re-discovery re-reads ~13 GB of git
        # data for a handful of missed events.
        cachePurgeIntervalSeconds = 21600;

        gitIdentity = {
          name = "Lars Artmann";
          email = "git@lars.software";
        };
      };
    };
  };
}
