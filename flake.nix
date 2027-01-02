{
  description = "Lars nix-darwin + NixOS system flake - Modular Architecture with flake-parts";

  nixConfig = {
    extra-experimental-features = [
      "nix-command"
      "flakes"
      "pipe-operators"
    ];
    warn-dirty = false;
  };

  inputs = {
    # FLOATING nixos-unstable (2026-11-06): the fe13242 rev-pin (2026-10-15,
    # gen 939) was LIFTED by owner directive ("EVERYTHING on the latest
    # version"). History: the pin rolled back the 2026-10-20 tip 02c087f3,
    # which broke the toplevel in five places at once (aw-core peewee==3.*,
    # the linux-7.3 r8125.ko.cer module path, signoz patch context, templ
    # runtime drift, dms-shell 2.0.0 installPhase; ten stale FOD hashes
    # downstream). The lift is proof-gated: every defect above must come
    # back green under `nix build .#nixosConfigurations.evo-x2.config.system
    # .build.toplevel --keep-going` (aw-core AND linux-7.3-modules
    # realized) before the float commits; anything upstream still broken
    # gets re-pinned per-input with a fresh LIFT observable, not a blanket
    # rollback. The float also retires the nixpkgs-unstable follow input
    # (five go-1.27.3-floor consumers collapsed back onto this root) and
    # lifts the hermes-agent patchelf#672 blocker (unstable patchelf
    # contains the fix its patchelfFixed patch targets).
    # 2026-11-12 DURABLE PIN at f4a03c00 (the deploy-997 §f.16 design, now
    # forced by evidence): unstable tip still ships patchelf 0.15.2
    # (probed 2026-11-12) which mispairs hermes's patchelfFixed — neutralized
    # for hermes via the dedicated nixpkgs-hermes input below — AND tip's
    # newer stdenv broke the 2026-11-11 tool floats (cvagent/journal/
    # discordsync/pma: proof4 red under tip, proof2 green under f4a03c00).
    # f4a03c00 is the proof2-proven graph. LIFT: unstable ships patchelf
    # >= 0.19 again AND the floated tools build green on the floated rev
    # (keep-going toplevel proof).
    # PIN LIFTED 2026-11-20 (owner directive: "nixpkgs SHOULD NEVER be
    # REV-PINNED! NEVER!") — root nixpkgs floats on nixos-unstable again.
    # The patchelf half of the written LIFT is unmet (tip still ships
    # patchelf 0.15.2, probed 2026-11-20) but stays DELEGATED to
    # nixpkgs-hermes, exactly as the pin comment already routed it — the
    # root never needed to freeze for hermes. The tools half is proof-gated
    # like the 11-06 lift: keep-going toplevel with the floated tools
    # realized before this float deploys; anything still broken upstream
    # gets a fresh per-input pin with a concrete LIFT observable, never a
    # blanket root rollback.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # nixpkgs-unstable follow input REMOVED 2026-11-06: created 2026-10-25
    # (inboxclean go-1.27.3 floor vs the pinned root's go_1_27 1.27.2),
    # extended 2026-11-06 to file-and-image-renamer, go-taskqueue,
    # vision-review-agent and dankMaterialShell; the root nixpkgs float to
    # nixos-unstable made it redundant — all five follows collapsed back
    # to "nixpkgs".
    # RETIRED 2026-12-07: `nixpkgs-llama-rag` (a rev-pinned nixpkgs holding
    # llama.cpp 0.3.0 for services/llama-rag.nix) is GONE. The mid-model-load
    # CPU-spin that motivated it was attributed upstream (llama.cpp #19482) and
    # the 1.x HIP build escapes it by loading off the mmap path
    # (`--load-mode none`); llama-rag now runs the same root-nixpkgs HIP
    # derivation as llama-chat and llama-vlm. Do not re-add a scoped nixpkgs
    # here without a soak verdict for the new build.
    # 2026-11-12: hermes-agent's patchelfFixed patch targets 0.19-era
    # patchelf source; unstable's default regressed to 0.15.2 (f4a03c00 and
    # tip both ship it), so routing hermes's nested nixpkgs to the root
    # mispairs the pair (4/6 hunks) and poisons the ffmpeg/node chain under
    # it. This dedicated input hands hermes the gen-992/gen-997-proven
    # graph (f9a75f41, patchelf 0.19.2) while the root serves everything
    # else — the 2026-10-25 follower-toolchain-skew pattern (the retired
    # nixpkgs-llama-rag was its first instance). Drop when unstable's
    # patchelf is >= 0.19 again.
    nixpkgs-hermes.url = "github:NixOS/nixpkgs/f9a75f41be3a74eab55d3a7679d34ad6cc0da977";
    nix-darwin = {
      url = "github:LnL7/nix-darwin";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
    };

    # Add flake-parts for modular architecture
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
    };

    # Single flake-utils source — all inputs follow this to avoid 10+ duplicate instances
    flake-utils = {
      url = "github:numtide/flake-utils";
    };

    # Single nix-systems source — flake-utils follows this
    systems.url = "github:nix-systems/default";

    # uv2nix ecosystem — builds Python apps from uv.lock hermetically.
    # Consumed by pkgs/geometrikks.nix (services.geometrikks). Upstream org
    # renamed pyproject.build-systems -> build-system-pkgs; all three follow
    # our nixpkgs so the venv toolchain matches the host python313.
    uv2nix = {
      url = "github:pyproject-nix/uv2nix";
    };
    pyproject-nix = {
      url = "github:pyproject-nix/pyproject.nix";
    };
    pyproject-build-systems = {
      url = "github:pyproject-nix/build-system-pkgs";
    };

    # Single treefmt-nix source — dnsblockd, niri-session-manager follow this
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
    };

    # Add NUR (Nix User Repository) for other packages
    nur = {
      url = "github:nix-community/NUR";
    };

    # Helium Browser
    helium = {
      url = "github:schembriaiden/helium-browser-nix-flake";
    };

    # Add nix-homebrew for declarative Homebrew management
    nix-homebrew.url = "github:zhaofengli-wip/nix-homebrew";

    # Homebrew bundle for cask management
    homebrew-bundle = {
      url = "github:homebrew/homebrew-bundle";
      flake = false;
    };

    # Homebrew cask for headlamp and other GUI apps
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };

    # Niri scrollable-tiling Wayland compositor
    niri = {
      url = "github:sodiboo/niri-flake";
    };

    # OpenTelemetry TUI viewer
    otel-tui = {
      url = "github:ymtdzzz/otel-tui";
    };

    # Superfile terminal file manager (upstream flake — nixpkgs stuck at 1.3.3,
    # upstream v1.6.0 ships bubbletea-v2 preview reliability + sidebar config)
    superfile = {
      url = "github:yorukot/superfile";
    };

    # AMD NPU (XDNA) driver for Ryzen AI Max+ Strix Halo
    nix-amd-npu = {
      url = "github:robcohen/nix-amd-npu";
    };

    # Secrets management via sops + age
    sops-nix = {
      url = "github:Mic92/sops-nix";
    };

    # SilentSDDM - customizable SDDM theme with Catppuccin support
    silent-sddm = {
      url = "github:uiriansan/SilentSDDM";
    };

    # Declarative disk partitioning — geometry-spec only for SystemNix:
    # diskoConfigurations.samsung-tlc is an eval-checked reference of the
    # live Samsung layout (NOT imported by nixosConfigurations — see
    # disko/samsung-tlc.nix). No module consumers; input kept for the
    # disko CLI (dry-run script rendering / rescue use).
    disko = {
      url = "github:nix-community/disko";
    };

    # SigNoz observability platform sources (flake = false, packaged in
    # _signoz-packages.nix). Branch-ref governed per the 2026-09-16 pin
    # policy: 2026-09-18 bump lifted the pre-09-13 INTERIM pins after the
    # probe+build passed (sonic is STILL v1.14.1 upstream — the Go-1.26
    # patches in modules/nixos/services/patches/ stay until SigNoz bumps
    # sonic >= 1.15). Bump = migration-review class: pkg/sqlmigration
    # (metadata DB) runs at signoz start, the collector's ClickHouse
    # schema-migrator runs pre-start — review new migrations before
    # deploying a moved rev.
    # Pin LIFTED 2026-11-06 (owner directive "everything latest"; back on
    # ?ref=main). The 2026-10-23 pin existed because main's go.mod moved the
    # sonic version context so the Go-1.26 patches in
    # modules/nixos/services/patches/ stopped applying (`signoz-…-patched`
    # failed its hunks) and the pnpm deps hash re-staled. Re-proof duties on
    # this float: `nix build .#signozPkg --no-link` (refresh the patches or
    # drop them where sonic >= 1.15 landed) + the migration-review class for
    # new pkg/sqlmigration / ClickHouse schema-migrator entries at the
    # deployed rev.
    signoz-src = {
      url = "github:SigNoz/signoz?ref=main";
      flake = false;
    };
    signoz-collector-src = {
      url = "github:SigNoz/signoz-otel-collector?ref=main";
      flake = false;
    };

    # paperless-gpt — AI metadata enrichment + custom-field extraction for
    # Paperless-ngx (github:icereed/paperless-gpt, MIT). TAG-PINNED at the
    # latest release (v0.31.0 as of the 2026-11-06 bump from v0.28.0) so the
    # vendorHash + npmDepsHash in pkgs/paperless-gpt.nix stay reproducible;
    # bump tag + both hashes together (a moving ref would re-break the FODs
    # on every lock update — the vendorHash-shim churn class documented in
    # lib/lars-packages.nix).
    paperless-gpt-src = {
      url = "github:icereed/paperless-gpt/v0.31.0";
      flake = false;
    };

    nix-ssh-config = {
      url = "github:LarsArtmann/nix-ssh-config";
    };

    # The fleet's minimum base package set (github:LarsArtmann/nix-base):
    # the packages SystemNix's common base and small hosts share with
    # pbx-artmann and KanyuNix. The module wiring lives in the host/platform
    # files; nix-base.gui.helium = false here because SystemNix wraps helium
    # itself (Widevine, flags, extension).
    nix-base = {
      url = "github:LarsArtmann/nix-base";
    };

    # Crush AI Agent Configuration — global AI assistant settings
    # This ensures AGENTS.md and all references are synced across machines
    crush-config = {
      url = "git+ssh://git@github.com/LarsArtmann/crush-config?ref=refs/heads/master";
    };

    # tracking-papers — printable paper trackers + the print pipeline
    # (print-supplements-weekly app + vendored print-safe) consumed by the
    # supplements-weekly-print timer module. PRIVATE repo → git+ssh form
    # (`github:`-type private inputs fetch as anonymous tarballs and 404 on
    # CI); floats on main (owner-repo doctrine — never pin; this repo's
    # default branch is main, unlike most owner repos). Infra follows
    # (nixpkgs + flake-parts) live in the group at the end of the inputs
    # attrset; go-nix-helpers deliberately NOT followed (its locked rev
    # differs from root's — the bank-sync FOD-mismatch trap).
    tracking-papers = {
      url = "git+ssh://git@github.com/LarsArtmann/tracking-papers?ref=refs/heads/main";
    };

    # dnsblockd — DNS blocklist service with block pages and blocklist processing
    # 2026-11-24 css-gate incident, resolved upstream: the 2026-11-18-era note
    # about a lock-node rollback was stale (no dnsblockd node ever persisted in
    # flake.lock — the input lazy-fetches the branch tip). GitHub master sat at
    # 9fe62ce7 (2026-11-10, css regenerated at tailwind 4.3.4) while the locked
    # nixpkgs moved to tailwindcss 4.3.5, so the build-time freshness gate
    # failed on every deploy since. Upstream fix: 316 unpushed commits landed
    # (pushed 2026-11-24), tip 29bd8068 carries css regenerated at 4.3.5
    # (9054067c, 02:01) — BOTH packages (#dnsblockd, #dnsblockd-base, templ+css
    # gates included) build green first-hand.
    dnsblockd = {
      url = "git+ssh://git@github.com/LarsArtmann/dnsblockd?ref=refs/heads/master";
    };

    wallpapers-src = {
      url = "git+ssh://git@github.com/LarsArtmann/wallpapers?ref=refs/heads/master";
      flake = false;
    };

    # Hermes AI Agent — Discord/gateway agent platform.
    # RE-VERIFY ON BUMP: the projects-access wiring depends on upstream env
    # behavior — TERMINAL_CWD surviving as the terminal default unless
    # config.yaml sets terminal.cwd (gateway/run.py resolve_placeholder_terminal_cwd,
    # cwd_placeholder.py) and HERMES_WRITE_SAFE_ROOT confining write_file/patch.
    # Both verified against the source 2026-08-21 @ 63c6d9a4 (v0.20.4) and
    # re-verified 2026-09-04 @ d3630f85 (v0.21.0): symbols intact, env flow
    # unchanged; upstream commit 31561e37 additionally BLESSES the
    # env bridge (the deprecation warning now reads the .env FILE — env
    # TERMINAL_CWD is "legitimate" per its docstring). A bump that changes
    # either silently changes agent workspace/write semantics
    # (tests/test-hermes.nix covers the env wiring, not the upstream Python
    # behavior).
    hermes-agent = {
      # INTERIM-ROLLBACK (2026-10-02): the 09:31 auto lock update re-locked
      # hermes-agent to 10c6188d, whose flake eval-forces the
      # `hermes-python-source` FOD (IFD class) — `nix flake check --no-build`
      # (the pre-commit gate) fails with "path …-hermes-python-source is not
      # valid" while bafb42b4 evals clean (verified by lock swap 2026-10-02).
      # The url above stays unpinned so a later
      # `nix flake lock --update-input hermes-agent` can move forward;
      # do NOT blanket-update back to a rev that breaks the eval gate. Drop
      # this rollback once an upstream rev evals green under --no-build.
      # ROLLBACK REPLAY (2026-10-07 19:00): the daemon's blanket lock updates
      # advanced 0e21933 (via 489c1ac) whose WEB frontend fails TypeScript
      # typecheck (TS1484 'SessionFilterCategory' type-only import under
      # verbatimModuleSyntax, web-0.0.0 buildPhase) — deploy blocked until
      # pinned back to e76fb95, the rev behind the proven 17:22 generation.
      # Blanket `nix flake update` keeps re-introducing this class; move the
      # input forward ONLY after `nix build
      # .#nixosConfigurations.evo-x2.config.system.build.toplevel` passes.
      # REV-PINNED 2026-10-25 at 0329638c (patchelf#672 patch context vs the
      # root pin's patchelf 0.15.2); PIN LIFTED 2026-11-06 when the root
      # nixpkgs floated to nixos-unstable (its patchelf contains #672, so
      # upstream 5a5aa9a+'s patchelfFixed patch applies and pm-ripgrep/
      # pm-node patchPhase must come back green in the toplevel proof — the
      # proof is the gate for this re-float).
      # RE-PINNED 2026-11-12 at 21ae0e12 (the gen-992/gen-997-proven rev,
      # live in both deployed generations): upstream d1db1bc6's nested
      # patchelfFixed packaging regressed AGAIN (their patchelf-0.15.2 +
      # patch pair rejects 4/6 hunks, poisoning the ffmpeg/node/pnpm/
      # hermes chain — the 2026-11-09 gen-992 arc, recurring). 21ae0e12's
      # own nested lock is self-consistent (deployment-proven) and carries
      # the env-bridge blessing (31561e37, 2026-08-20, is an ancestor).
      # LIFT: upstream re-syncs their nested patchelf packaging/patch pair
      # + keep-going toplevel proof with hermes-agent realized on the
      # floated rev.
      # PIN LIFTED 2026-12-10 (lift ritual complete): upstream tip 770108ef
      # (past v1.0.0) is green through this graph — keep-going toplevel proof
      # rc=0 with hermes-agent realized (venv, webapp, tui, pm chain) plus
      # checks.x86_64-linux.hermes, on a frozen worktree. The 4/6-hunk
      # mispairing is gone under nixpkgs-hermes: upstream's nix/pm-packages.nix
      # (the patchelfFixed pair) is byte-identical to 21ae0e12's. The forward
      # move needed one consumer fix: the `dingtalk` extra left upstream (now a
      # Hermes Labs plugin) and was dropped from hermes.nix
      # extraDependencyGroups — naming a removed extra fails every evo-x2
      # eval. The lock holds the proven rev; the URL tracks main again.
      url = "github:NousResearch/hermes-agent?ref=main";
    };

    # monitor365 — Device monitoring agent (Rust)
    monitor365 = {
      # UNPINNED 2026-11-03: the wasm-bindgen 0.2.130 tarball-hash paste
      # (lofzu1Ubn…) landed on origin/master (ebfa4056f, pasted in
      # nix/tools.nix by the in-flight session); pin 10d25291 dropped and
      # the input re-floated — toplevel proof green same day.
      url = "git+ssh://git@github.com/LarsArtmann/monitor365?ref=refs/heads/master";
    };

    # domains — Terraform DNS management (Namecheap). Consumed ONLY for
    # the `ci-watchdog` app program (services.ci-watchdog): the GitHub
    # Actions canary watchdog that treats runner-health.yml's every-30-min
    # scheduled run as the Actions-liveness canary. Forgejo-primary repo;
    # github: points at the kept-current push mirror.
    domains = {
      url = "git+ssh://git@github.com/LarsArtmann/domains?ref=refs/heads/master";
    };

    # storage-collector — filesystem capacity tracking daemon (Rust).
    # Private GitHub repo. Flake-input fetches happen outside the build
    # sandbox with the user's git credentials, so `github:` works where
    # in-build cargo git deps broke monitor365. NOTE: its nested
    # `collector-utils` sub-input is pinned to a LOCAL git+file path
    # (~/projects/collector-utils, ahead of origin) — builds need that
    # sibling checkout until collector-utils is pushed and the sub-input
    # moves to `github:`.
    storage-collector = {
      url = "git+ssh://git@github.com/LarsArtmann/storage-collector?ref=refs/heads/master";
    };

    # PapDashboard — event-sourced alert hub with NPU insight enricher (Go)
    papdashboard = {
      url = "git+ssh://git@github.com/LarsArtmann/PapDashboard?ref=refs/heads/master";
      # nixpkgs deliberately NOT followed (bank-sync/qmd vendorHash doctrine):
      # upstream derives its vendorHash against ITS pinned buildGoModule —
      # following our nixpkgs invalidates it on every bump (2026-09-17: 4
      # revs hunted in one evening, every one hash-mismatched under the
      # b1b87598 buildGoModule).
    };

    # InboxClean — Gmail AI assistant: web dashboard + incremental sync (Go)
    inboxclean = {
      # Floats on upstream master (owner directive 2026-10-25: "inboxclean
      # should never be pinned"). The go.mod 1.27.3 toolchain floor is met
      # via the nixpkgs-unstable follow, not by holding this rev back.
      # The 2026-11-06 templ-API hard pin (e553c510, go-cqrs-lite/catalog
      # docserver vs templ 0.3.1100 JoinURLErrs removal) was LIFTED
      # 2026-11-10: upstream master (5021c927) ships the regenerated catalog
      # and `.#inboxclean` compiles at tip (pre-deploy-check green before
      # the switch). Allowlist row removed per the pin-audit lift rule.
      url = "git+ssh://git@github.com/LarsArtmann/InboxClean?ref=refs/heads/master";
    };

    # pim-sync — Google People ↔ Stalwart CardDAV contacts sync (Go):
    # oneshot sync-contacts + jittered 5min timer; Stalwart is the single
    # truth, Google a sync edge. Consumed as a NixOS module ONLY
    # (inputs.pim-sync.nixosModules.default → services.pim-sync); the
    # wrapper (modules/nixos/services/pim-sync.nix) layers the package
    # pin, onFailure routing + registry/catalog entries. PRIVATE repo →
    # git+ssh URL (cv/crm/monitor365 pattern); all its Go deps are PUBLIC
    # (go proxy), so no GOPRIVATE plumbing. Flip-ready DISABLED (enable =
    # false in configuration.nix) until the owner gates land — plan:
    # docs/planning/2026-11-04_19-35_pim-sync-systemnix-integration-wave.md
    pim-sync = {
      url = "git+ssh://git@github.com/LarsArtmann/pim-sync?ref=refs/heads/master";
    };

    # audiblesync — event-sourced Audible library tracker WebUI (Go +
    # templ + go-cqrs-lite system/metaengine + cqrs-htmx): per-book sync
    # state, activity feed, SSE live updates, /healthz. Exports
    # nixosModules.default owning BOTH Audible services (WebUI + weekly
    # archive oneshot + dirs + timer; extraction wave 2026-11-15 — the
    # wrapper modules/nixos/services/audiblesync.nix now only layers the
    # fleet concerns and carries the ONE dashboard tile). PUBLIC repo →
    # plain github URL (emeet-pixyd pattern); probe-before-lock discipline:
    # build the rev outside the lock BEFORE re-locking (PapDashboard CI
    # retirement doctrine).
    audiblesync = {
      url = "git+ssh://git@github.com/LarsArtmann/audiblesync?ref=refs/heads/master";
    };

    # NixOS hardware profiles (Raspberry Pi, etc.)
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
    };

    # EMEET PIXY webcam auto-activation daemon
    emeet-pixyd = {
      url = "github:LarsArtmann/emeet-pixyd?ref=master";
    };

    # Niri session manager — automatic window save/restore
    niri-session-manager = {
      url = "github:LarsArtmann/niri-session-manager";
    };

    # offline-banner — yellow offline banner strip (Quickshell layer-shell)
    # on every monitor while offline; consumed as a NixOS module ONLY
    # (services.offline-banner). Extracted from this repo's
    # modules/nixos/desktop/offline-banner.nix 2026-10-16 at v3 behavior
    # (bar push-down, last-online caption, click-dismiss); the local wrapper
    # module keeps the systemnix: layer namespace for live parity.
    offline-banner = {
      url = "github:LarsArtmann/offline-banner?ref=refs/heads/master";
    };

    # pink-ribbon — fluffy pink bow that follows the pointer while the clock is
    # in 19:00-21:00 or 01:00-03:00 or the pointer moves fast (Quickshell
    # overlay on a wlr layer of the overlay layer, plus a libinput tracker in
    # Go). Standalone repo, one NixOS module; the wrapper module
    # modules/nixos/desktop/pink-ribbon-cursor.nix imports it and
    # platforms/nixos/system/configuration.nix enables
    # services.pink-ribbon-cursor. The niri layer rule that keeps the bow out
    # of screencasts lives with the niri config
    # (platforms/nixos/desktop/niri-wrapped.nix).
    pink-ribbon = {
      url = "github:LarsArtmann/pink-ribbon?ref=refs/heads/master";
    };

    # quotaboard — AI coding-plan quota dashboard (Z.ai GLM + Synthetic):
    # web UI + JSON API + DankMaterialShell bar widget (dms-plugin/).
    # Native-since-inception Forgejo-primary repo (2026-11-02, media-atlas
    # precedent): created PRIVATE via SSH push-to-create on the local
    # Forgejo (canonical), GitHub twin created PRIVATE for the push mirror.
    # Consumed as a HOME module ONLY (quotaboard.homeModules.quotaboard):
    # user systemd service (services.quotaboard) + DMS bar widget via
    # programs.dank-material-shell — wired in desktop/quickshell.nix.
    # PRIVATE repo → git+ssh URL (cv/crm pattern). All its Go deps are
    # PUBLIC (go proxy), so its FODs need no private-repo plumbing; the
    # nixpkgs follows keep the lock dedup honest.
    # ai-meter — loopback metering proxy every OpenAI-compatible AI call on
    # the host routes through: tokens, reference cost, latency, one span per
    # call, the durable ledger and admission control. Extracted from
    # pkgs/ai-meter (2026-11-26). Consumed for its `packages.<system>.ai-meter`
    # ONLY; the NixOS module, dashboard, health checks and VM test stay in
    # this repo. PRIVATE repo -> git+ssh URL. Not stdlib-only since 2026-12-07:
    # several LarsArtmann modules, vendored by the flake's own FOD
    # (nix/vendorHash.nix there), which checks.ai-meter-spend-promql reuses.
    # The follows keep the lock dedup honest.
    ai-meter = {
      url = "git+ssh://git@github.com/LarsArtmann/ai-meter?ref=refs/heads/master";
    };
    # paperless-facts: answers the seven accounting questions for every
    # document of the Paperless corpus (invoices and receipts) and serves
    # them over a loopback HTTP API (services.paperless-facts on evo-x2).
    # Consumed for its `packages.<system>.paperless-facts` ONLY; the NixOS
    # module, the token mint, the sync timer, the vHost and the checks
    # stay in this repo. PRIVATE repo (Forgejo-primary with a GitHub
    # twin), so the git+ssh URL like ai-meter.
    paperless-facts = {
      url = "git+ssh://git@github.com/LarsArtmann/paperless-facts?ref=refs/heads/master";
    };
    # touchbase: the outbound-touchpoint engine (github:LarsArtmann/
    # touchbase): a daily scan plans birthday postcards and meeting-request
    # letters for the owner's contacts, an LLM researches and drafts each
    # one behind a hard gate (no verified address, no birthday, no money
    # signal, or an opt-out means zero tokens), the PDF is staged as a
    # DRAFT at Pingen, and sending stays a human act. Consumed for its
    # `packages.<system>.default` (the daemon) AND its
    # `nixosModules.default` (services.touchbase: the options, the unit and
    # its hardening, after the invoices-dashboard thin-layer pattern; this
    # repo adds the host facts in modules/nixos/services/touchbase.nix). PRIVATE
    # repo (Forgejo-primary with a GitHub twin), so git+ssh like
    # paperless-facts. Its two private Go dependencies (go-aichat,
    # go-birthday) are the upstream's own `?rev=` pins: they stay its lock
    # nodes (the lock audit never follows a pin).
    touchbase = {
      url = "git+ssh://git@github.com/LarsArtmann/touchbase?ref=refs/heads/master";
    };
    # pingen-spike: the CLI the touchbase daemon runs for the Pingen draft
    # upload (`create-batch --json --dir <staging dir>`; its credentials
    # reach it only through PINGEN2_* in the environment). Consumed for its
    # `packages.<system>.default`, which the touchbase unit names by store
    # path (`--pingen-cli`): the PATH of a unit is not the system's.
    # PRIVATE repo, git+ssh like touchbase.
    pingen-spike = {
      url = "git+ssh://git@github.com/LarsArtmann/pingen-spike?ref=refs/heads/master";
    };
    # business-networking: the `bn` CLI (birthday-driven networking, the
    # owner's working list of contacts and Wikidata businesspeople in target
    # birth windows) and `bn web`, its read-only dashboard. Consumed for its
    # `packages.<system>.default` (bin/bn) ONLY: on the PATH through
    # lib/lars-packages.nix and served by the business-networking unit
    # behind bn.<domain> (the NixOS module, the vHost, the checks and the
    # VM test stay in this repo). PRIVATE repo (Forgejo-primary with a
    # GitHub twin), so git+ssh. Its license is proprietary: the package is
    # built with allowUnfree inside the upstream flake, never here.
    business-networking = {
      url = "git+ssh://git@github.com/LarsArtmann/business-networking?ref=refs/heads/master";
    };

    # stargazer-log: the GitHub stars log of the fleet's public repositories
    # (github:LarsArtmann/stargazer-log, a Go dashboard: the census of every
    # stargazer of the owner's public repositories, swept from the GitHub API
    # behind a ten-minute TTL and served at stargazer-log.<domain>).
    # Consumed for its `packages.<system>.default` (bin/stargazer-log) and
    # its `passthru.brandAssets` (the dashboard tile's mark, which rides the
    # same rev as the binary). The unit, the vHost, the checks and the
    # runbook stay in this repo (modules/nixos/services/stargazer-log.nix).
    # PUBLIC repo, so https.
    stargazer-log = {
      url = "github:LarsArtmann/stargazer-log?ref=refs/heads/master";
    };

    # The four services of 2026-12-31 (the data-mesh intake): owner products
    # that export a package and no NixOS module, so each unit, its vHost, its
    # checks and its runbook are authored here (the stargazer-log pattern).
    # All four are PUBLIC repos, so https. Each is consumed for its
    # `packages.<system>.default` alone.

    # GmbH: the compliance engine for German GmbHs (github:LarsArtmann/GmbH,
    # Go module github.com/gmbhg/compliance; bin/hgb-engine checks annual
    # financial statements against HGB §238-§335b and serves the dashboard at
    # gmbhg.<domain>). Truth store: one SQLite database under /var/lib/gmbhg,
    # backed up nightly (modules/nixos/services/gmbhg.nix). Proprietary
    # license: built with a scoped allowUnfreePredicate inside the upstream
    # flake, never here.
    GmbH = {
      url = "github:LarsArtmann/GmbH?ref=refs/heads/master";
    };

    # german-business-contract-automation: inter-GmbH loan netting and six
    # German contract documents as Markdown and PDF/A-2b
    # (github:LarsArtmann/german-business-contract-automation; bin/
    # business-contract-automation `serve`, at contracts.<domain>). Writes
    # nothing in `serve`: its state is the input YAML the owner holds.
    # Proprietary license, allowed inside the upstream flake as above.
    german-business-contract-automation = {
      url = "github:LarsArtmann/german-business-contract-automation?ref=refs/heads/master";
    };

    # legal-graph-ai-system: the e-invoicing law of Poland and the EU as a
    # curated knowledge graph with hybrid search over the legal-cases corpus
    # (github:LarsArtmann/legal-graph-ai-system; bin/server at
    # legal-graph.<domain>). The graph is Go source and the corpus is a
    # read-only checkout, so the service owns no truth (modules/nixos/
    # services/legal-graph.nix).
    legal-graph-ai-system = {
      url = "github:LarsArtmann/legal-graph-ai-system?ref=refs/heads/master";
    };

    # ksef-sandbox: the offline emulator of Poland's KSeF v2 API
    # (github:LarsArtmann/ksef-sandbox; bin/ksef `serve --mode ksef-demo`),
    # the stand-in the `invoices` CLI submits against. Loopback only and
    # offline by construction; its state is a sandbox, never truth
    # (modules/nixos/services/ksef-sandbox.nix). MIT.
    ksef-sandbox = {
      url = "github:LarsArtmann/ksef-sandbox?ref=refs/heads/master";
    };

    quotaboard = {
      # LOCK REVERTED 2026-11-06 (0161f384 → 61801b11, unproven-float
      # rollback per the float doctrine): the peer-daemon float to
      # 0161f384 ships a vendored tree inconsistent with its own go.mod
      # (dozens of "explicitly required in go.mod, but not marked as
      # explicit in vendor/modules.txt" — builder exit 1, first-hand
      # float-proof-20261106-225127.log). 61801b11 is the last state the
      # toplevel built through. Re-float ONLY when upstream lands a
      # consistent `go mod vendor` and the toplevel proof goes green.
      url = "git+ssh://git@github.com/LarsArtmann/quotaboard?ref=refs/heads/master";
    };

    # Treefmt formatter with auto-discovery for nix fmt
    treefmt-full-flake = {
      url = "github:LarsArtmann/treefmt-full-flake";
    };

    # templ — shared input for the templ compiler. ALWAYS LATEST (owner
    # directive 2026-10-25, matching the pin policy: float unless upstream
    # is BROKEN).
    #
    # The 2026-10-23 rev pin band-aided a CONSUMER parity rule, not a
    # broken upstream: templ >= 0.3.1084 (a-h/templ c5e4cc74, #1454
    # "tighten rules on mixed-case attribute names") makes the GENERATOR
    # emit `templruntime.NewAttributeExpression`, which the consumer's
    # go.mod runtime must also provide. overview and InboxClean both still
    # declare github.com/a-h/templ v0.3.1070, so FORCING this CLI into
    # their builds (the former `templ-cli.follows` / `templ.follows`
    # lines) is what produced `undefined: NewAttributeExpression`.
    # Both consumers now build with their OWN templ input (v0.3.1070 tag,
    # the same version their go.mod declares), so this input floats with
    # no effect on them; regenerate by hand only with the consumer's CLI.
    #
    # Build-tool binary, NOT a vendored Go module (*_templ.go files are
    # committed), so following it carries no vendorHash/FOD exposure.
    # nixpkgs deliberately NOT followed (templ's go-modules FOD is
    # validated against its own pin) — see lib/lock-audit.nix.
    templ = {
      url = "github:a-h/templ?ref=main";
    };

    # todo-list-ai — AI-powered CLI tool for extracting TODOs from codebases
    # Was INTERIM-pinned to f9f3b335 (2026-09-13: auto-commit left the frozen
    # bun lockfile stale); master verified BUILDABLE at HEAD 2026-09-16
    # (package build probe passed) — pin dropped per the pin policy.
    todo-list-ai = {
      url = "git+ssh://git@github.com/LarsArtmann/todo-list-ai?ref=refs/heads/master";
    };

    # library-policy — Banned/vulnerable library detector for Go projects
    # ?ref=master since 2026-09-17: upstream ef02247 fixed the build chain
    # (toolchain bumped to go_1_27 for the samber-do-auditlog go.mod floor,
    # vendorHash refreshed; FOD + package verified). Bumps flow via
    # `nix flake lock --update-input library-policy --refresh`.
    library-policy = {
      # UNPINNED 2026-11-03 (go-health-dashboard fix) and re-pinned
      # 2026-11-06 for the templ-API-removal class; PIN LIFTED AGAIN
      # 2026-11-11: upstream tip 088aaf2 regenerated at templ v0.3.1100 —
      # lock-free probe builds the package green (its own lock carries the
      # regenerated templ-components). Floats on ?ref=refs/heads/master;
      # bumps flow via `nix flake lock --update-input library-policy
      # --refresh`.
      url = "git+ssh://git@github.com/LarsArtmann/library-policy?ref=refs/heads/master";
    };

    # file-and-image-renamer — AI-powered screenshot renaming tool
    file-and-image-renamer = {
      # Was INTERIM `git+file:///home/lars/projects/file-and-image-renamer` -
      # a local-path pin that broke every CI eval (same class as art-dupl,
      # 2026-09-15). Flip condition satisfied: commit 494c9b7 (the vendorHash
      # refresh forced by the go-nix-helpers /vN fix) is origin/master HEAD
      # (verified via branches-where-head, 2026-09-16). git+ssh fetches on CI
      # via the NIX_DEPLOY_KEY_FILE_AND_IMAGE_RENAMER read-only deploy key.
      # Branch-ref governed (pin policy 2026-09-16: ?ref=master as much as
      # possible; the lock holds the exact rev until an explicit update).
      # PIN LIFTED 2026-11-13 (was a TEMPORARY HARD PIN 2026-11-06 on the
      # templ-API-removal class, then re-diagnosed 2026-11-11). The real
      # blocker was NOT a stale committed vendor/ tree — vendor/ is
      # GITIGNORED here (`.gitignore:102`), so the nix build re-vendors
      # every time; what was stale were the repo's per-dep `*-src` flake
      # pins lagging its own go.mod (templ-components v1.26.0 vs v1.27.0,
      # cqrs-htmx rev-357cdfc vs v4.16.0, plus cmdguard/go-output/
      # go-health/go-health-dashboard/go-datastar/go-sse). Upstream fix
      # 2026-11-13 (cc4ed62a): every pin aligned to the go.mod requirement
      # + vendorHash re-derived; clean-tree package build green, lock-free
      # probe at that rev green. Floats on ?ref=refs/heads/master; bumps
      # flow via `nix flake lock --update-input file-and-image-renamer
      # --refresh`.
      url = "git+ssh://git@github.com/LarsArtmann/file-and-image-renamer?ref=refs/heads/master";
    };

    # nsfw-classifier — Go/ONNX NSFW image classifier. Backend for the
    # browser extension that helium auto-loads (platforms/common/packages/
    # base.nix --load-extension): with default settings the extension
    # auto-discovers nsfw.home.lan:<ports.nsfw> and pairs via the /readyz
    # token that services.nsfw-classifier provides (--pair-token auto).
    # nixpkgs FOLLOWS root since 2026-10-07: root (fe1324228 as of the
    # 2026-10-19 go-1.27.2 wave) ships go_1_27 = 1.27.2 (direct-eval
    # verified 2026-10-19; rev-cite toolchain facts, they rot) and the
    # go-modules FOD rebuild on the flip verified the vendorHash holds. Deliberate
    # entry dropped from lib/lock-audit.nix in the same change.
    nsfw-classifier = {
      # Remote master since 2026-10-10; deploy-key fetch. LIFTED 2026-11-03:
      # the 2026-10-28 pin (58d398dc) guarded the F0.3 telemetry refactor that
      # landed half-wired — upstream finished it (telemetry handler,
      # Server.telemetryPath, writeErr all present; first-hand go build at
      # b43a6da7 clean) and the pin row left lib/flake-input-pin-audit.nix.
      url = "git+ssh://git@github.com/LarsArtmann/nsfw-classifier?ref=refs/heads/master";
    };

    # crush-daily — Daily AI-powered insights from Crush development databases
    crush-daily = {
      url = "git+ssh://git@github.com/LarsArtmann/crush-daily?ref=refs/heads/master";
    };

    # bank-sync — Wise/Qonto bank transaction sync into SQLite + dashboard
    bank-sync = {
      # PIN LIFTED 2026-11-14 (owner directive: LarsArtmann inputs are
      # NEVER pinned — fix upstream). The 2026-11-14 "crash-loop" was a
      # FALSE-POSITIVE in bank-sync's journal preflight: cqrs keys streams
      # bare since the 2026-10-17 disk-truth wave while the prod journal
      # still holds pre-wave display-form keys ("<type>:StreamMarker:<id>",
      # 123k rows at v2700), and the preflight counted only the bare form —
      # every healthy stream read "journal has 0 event(s)" and the daemon
      # refused to boot despite the engine's sticky legacy-key fallback
      # serving that journal perfectly. The rollback pin NEVER RESTORED
      # SERVICE (the pressure gate blocked its deploy; service down 5h+).
      # Fixed upstream at 8e170d05: resolveJournalCount mirrors
      # resolveStreamKey (legacy form first, bare fallback); genuine
      # divergence still refuses. Regression test pins the prod key shape.
      # Floats on ?ref=refs/heads/master per the pin policy.
      url = "git+ssh://git@github.com/LarsArtmann/bank-sync?ref=refs/heads/master";
    };

    # journal — the accounting kernel: chart of accounts, double-entry
    # journal, bank reconciliation against invoices, period close, VAT
    # (PRIVATE repo: github: URL + CI deploy key, cv/crm pattern). CLI over
    # a local SQLite journal + the Hauptbuch web dashboard (journal-serve
    # unit: loopback 127.0.0.1:8484, registry vHost journal.home.lan at
    # layer 2 protected — owner g-2 answer 2026-10-26; upstream keeps the
    # loopback-only bind until T16 passkey auth). Consumes bank-sync's
    # transactions.v1 exports.
    # NON-FOLLOWER class (own nixpkgs/go-nix-helpers lock, go.mod floor
    # 1.27.2): upstream's baked vendorHash reproduces under its own
    # validated build env (first-hand probe 2026-10-19 at ba60fe0d), so no
    # follows overrides and no consumer-side shim. Its lock's only private
    # dep node is go-cqrs-lite (CI key already exists).
    journal = {
      # PIN LIFTED 2026-11-11 (templ-API-removal class): upstream regenerated
      # at templ v0.3.1100 (tip 0663476 lock-free probe builds the package
      # green, incl. the regenerated templ-components deps). Floats on
      # ?ref=refs/heads/master per the pin policy; bumps flow via
      # `nix flake lock --update-input journal --refresh`.
      url = "git+ssh://git@github.com/LarsArtmann/journal?ref=refs/heads/master";
    };

    # go-hotspot — churn × complexity hotspot analysis CLI: the code-risk
    # evidence source for the Overview dashboard (`/risk` fleet matrix +
    # per-project Code Risk cards). PUBLIC repo. NON-FOLLOWER class for
    # nixpkgs (deliberate table in lib/lock-audit.nix): upstream builds
    # against its own locked nixpkgs, so following would re-tool the
    # go-modules FOD on every root-nixpkgs bump (the journal/invoices wave
    # class). Its own flake's vendorHash is stale at the locked rev — the fix
    # is committed locally upstream (d647f65, UNPUSHED 2026-11-26), so
    # lib/lars-packages.nix carries the matching consumer shim; drop it once
    # the fix reaches the remote and the input floats past it. Evaluation-
    # only deps (flake-utils) follow the root, so the input adds no lock
    # nodes. Floats on ?ref=master per the pin policy; bumps flow via
    # `nix flake lock --update-input go-hotspot --refresh`.
    go-hotspot = {
      url = "github:LarsArtmann/go-hotspot?ref=master";
    };

    # go-paperless — journal's own lock pins this dep to a LOCAL
    # file:///home/lars/projects/go-paperless path, which only resolves on
    # this machine and kills CI eval the moment journal's inputs are
    # walked (2026-10-29 negative-tests controls). Root-follow pins the
    # same rev via the github remote; narHash verified identical.
    go-paperless = {
      url = "github:LarsArtmann/go-paperless";
      flake = false;
    };

    # timesheets — timesheet CLI + HTTP API server (PRIVATE repo: git+ssh
    # + CI deploy key, journal pattern). Event-sourced timesheets
    # (go-cqrs-lite v4, SQLite via --db); `timesheet serve` exposes the
    # REST/SSE API + go-health probes (timesheets-serve unit: loopback
    # 127.0.0.1:8109 behind the protected registry vHost
    # timesheets.home.lan — billing data, no app auth until usermgmt
    # ships). NON-FOLLOWER class: packages.default added upstream
    # 0304e2a with the go-modules vendorHash probed under its own lock
    # (go 1.27.2 source-tarball pin; first-hand probe 2026-11-10), so no
    # follows. Consumer vendorHash shim 2026-11-28 → 2026-11-29: upstream's
    # bake went stale behind a float, then 46da16c baked the got hash itself
    # and the line was dropped (lesson: docs/agents/nix-flakes.md).
    timesheets = {
      url = "git+ssh://git@github.com/LarsArtmann/timesheets?ref=refs/heads/master";
    };

    # invoices — multi-client invoice & timesheet generator CLI
    # (PRIVATE repo: git+ssh + CI deploy key). `invoices dashboard` is the
    # read-model dashboard over the invoice SQLite DB (invoices-dashboard
    # unit: loopback 127.0.0.1:8110 by upstream design — single-user CLI
    # dashboard, never LAN-exposed — behind the protected registry vHost
    # invoices.home.lan). NON-FOLLOWER class: upstream packages.default
    # bakes a vendorHash that reproduces under its own lock (re-proved
    # 2026-11-28 after upstream's own nix-hash-fix at 1175354c — the
    # consumer shim is dropped); the dashboard REQUIRES config.yaml in the
    # CWD (viper ".", no --config flag), so the unit's WorkingDirectory
    # is the data dir ~/invoices holding the production config of record.
    invoices = {
      # PIN LIFTED 2026-11-14 (owner directive: LarsArtmann inputs are
      # NEVER pinned — fix upstream). The 2026-11-14 "sqlc half-regen
      # compile break" was the global-gitignore footgun class: the
      # freshly generated paylink_assignments.sql.go stayed silently
      # untracked (~/.config/git/ignore `*.sql.go`), so only clean
      # checkouts (flake FOD, CI) failed. Fixed upstream at e5ea1549:
      # file tracked + repo-local `!internal/db/turso/*.sql.go`
      # negation makes the class unrepeatable here; package build green
      # through the repo's own flake first-hand. Floats on
      # ?ref=refs/heads/master per the pin policy.
      url = "git+ssh://git@github.com/LarsArtmann/invoices?ref=refs/heads/master";
    };

    # google-cloud-inventory — metadata-only GCP inventory scanner + web
    # dashboard (github:LarsArtmann/Google-Cloud-Inventory). Consumed for
    # nixosModules.google-cloud-inventory (dashboard unit, daily scan
    # oneshot/timer, package); SystemNix layers the protected vHost, Gatus
    # checks and dashboard tile in
    # modules/nixos/services/google-cloud-inventory.nix.
    google-cloud-inventory = {
      url = "git+ssh://git@github.com/LarsArtmann/Google-Cloud-Inventory?ref=refs/heads/master";
    };

    # index — project documentation indexer; the docs-archive-stats
    # home-manager timer records the dated-docs history TSV (which lives in
    # the index repo and rides its auto-commit) daily at 06:15.
    # go-nix-helpers deliberately NOT followed (bank-sync FOD-mismatch trap).
    index = {
      url = "git+ssh://git@github.com/LarsArtmann/index?ref=refs/heads/master";
    };

    # knowledge-graph — schema.org JSON-LD knowledge graph of people,
    # organizations and places; its Go generator (dotgen) renders the graph
    # and the Observable Framework site. Consumed for (1) the dotgen/search
    # CLIs on PATH (lib/lars-packages.nix) and (2) the static site served
    # at knowledge.<domain> from the Nix store (pkgs/knowledge-graph-site.nix,
    # modules/nixos/services/knowledge-graph.nix; runbook
    # docs/services/knowledge-graph.md). NON-FOLLOWER on nixpkgs: the
    # dotgen vendorHash is validated against upstream's own locked nixpkgs
    # (deliberate list in lib/lock-audit.nix); flake-parts + treefmt-nix
    # are eval-only and followed below.
    knowledge-graph = {
      url = "git+ssh://git@github.com/LarsArtmann/knowledge-graph?ref=refs/heads/master";
    };

    # go-taskqueue — projects-aware task work queue + agent pool (tq CLI).
    # 2026-09-17: interim git+file FLIPPED to github:?ref=master — the push
    # backlog landed on origin (master = 1c48478, incl. the vendorHash fix
    # from 1a4eb48). go-nix-helpers deliberately NOT followed (bank-sync
    # FOD-mismatch trap): the vendorHash was validated with upstream's
    # locked helper.
    # git+file INTERIM (2027-01-01, project-meta/overview precedent): the
    # effort-pin wave (bootstrap emits max, doctor judges the effective pin,
    # executor classes the stale-pin rejection permanent) sits in UNPUSHED
    # local commits — origin master is 1f68009a (bootstrap migration only),
    # HEAD ce9e8891; the installed 0.4.2@8d611cb re-planted xhigh and
    # classed the stale-pin rejection transient, and the live pool EXECUTES
    # that binary. Flip back to
    # github:LarsArtmann/go-taskqueue?ref=master after the owner push lands
    # past ce9e8891 and re-float.
    go-taskqueue = {
      url = "git+file:///home/lars/projects/go-taskqueue";
    };

    # summit-planner — local single-user conference-attendance & budget
    # planner (Go + go-cqrs-lite + cqrs-htmx identity bundle), served as
    # the loopback summit-planner.service (modules/nixos/services/
    # summit-planner.nix). PRIVATE repo: git+ssh + CI deploy key.
    # NON-FOLLOWER class for nixpkgs (invoices precedent): upstream
    # packages.default bakes a vendorHash that reproduces under its own
    # lock (first-hand probe 2026-11-21 at 8573311 from the remote ref);
    # see the summit-planner.nixpkgs deliberate row in lib/lock-audit.nix.
    # flake-parts + treefmt-nix DO follow the root (eval-only deps, and the
    # treefmt edge is guarded graph-wide).
    summit-planner = {
      url = "git+ssh://git@github.com/LarsArtmann/summit-planner?ref=refs/heads/master";
      inputs.flake-parts.follows = "flake-parts";
      inputs.treefmt-nix.follows = "treefmt-nix";
    };

    # storbi — inventory management web app (items, stock, orders,
    # packages/shipments; Go HTTP API + server-rendered Templ/HTMX UI over
    # SQLite), served as the loopback storbi.service (modules/nixos/
    # services/storbi.nix; runbook docs/services/storbi.md). PRIVATE repo:
    # git+ssh + CI deploy key (owner ceremony, not yet provisioned).
    # NON-FOLLOWER class for nixpkgs (invoices precedent): upstream's
    # packages.default bakes a vendorHash that reproduces under its own
    # lock — the three private Go deps (go-cqrs-lite, go-branded-id,
    # go-error-family) ride inputs of the storbi flake itself and are
    # vendored in a network-enabled FOD under ITS pins; see the
    # storbi.nixpkgs deliberate row in lib/lock-audit.nix. flake-parts
    # follows the root (eval-only dep); the treefmt edge under storbi's
    # go-nix-helpers follows the root too (the cvagent deep-hop class —
    # eval-only, the lock-audit demands it graph-wide).
    storbi = {
      url = "git+ssh://git@github.com/LarsArtmann/storbi?ref=refs/heads/master";
      inputs.flake-parts.follows = "flake-parts";
      inputs.go-nix-helpers.inputs.treefmt-nix.follows = "treefmt-nix";
    };

    # qmd — on-device hybrid search (BM25 + vector embeddings + LLM rerank)
    # for markdown and code; global CLI + MCP server (stdio/HTTP) for Crush.
    # nixpkgs is deliberately NOT followed: upstream's nodeModules FOD hash
    # was validated with upstream's own nixpkgs bun — a different bun version
    # can install a different node_modules tree and break the FOD hash.
    # Update by bumping the tag (and re-verifying the CLI + `qmd mcp`).
    qmd = {
      url = "github:tobi/qmd/v2.9.0";
    };

    # Shared Go libraries — single source of truth for all Go tool repos.
    # IMPORTANT: These are `flake = false` tarballs. They must NOT be
    # `follows`-overridden into Go tool flakes — the override changes vendored
    # Go module content, breaking vendorHash (fixed-output hash mismatch).
    # Only build-infra inputs (nixpkgs, go-nix-helpers, flake-parts,
    # treefmt-nix, systems) may be followed into Go tool flakes.
    go-finding = {
      url = "github:LarsArtmann/go-finding?ref=master";
      flake = false;
    };
    go-output = {
      url = "github:LarsArtmann/go-output?ref=master";
      flake = false;
    };
    gogenfilter = {
      url = "github:LarsArtmann/gogenfilter?ref=master";
      flake = false;
    };
    go-branded-id = {
      url = "github:LarsArtmann/go-branded-id?ref=master";
      flake = false;
    };
    go-filewatcher = {
      url = "github:LarsArtmann/go-filewatcher?ref=master";
      flake = false;
    };
    go-error-family = {
      url = "github:LarsArtmann/go-error-family?ref=master";
      flake = false;
    };
    cmdguard = {
      url = "github:LarsArtmann/cmdguard?ref=master";
      flake = false;
    };
    # cvagent — git history → CV facts + CV-repo mesh export (Code-To-CV-Agent).
    # Public repo; ?ref=master per the pin policy (locked rev held until an
    # explicit update; probe-build before any lock move). Flakes its own
    # packages.default (buildGoModule, go_1_27, own vendorHash) — no follows
    # on purpose, vendorHash stability. Consumed by lars-packages (PATH CLI)
    # and modules/nixos/services/cvagent.nix (scan+mesh timer).
    cvagent = {
      url = "git+ssh://git@github.com/LarsArtmann/Code-To-CV-Agent?ref=refs/heads/master";
    };
    # reports-system — report management web app (repo "testing", product
    # reports-system). Portable unit lives upstream (nixosModules
    # .reports-system, VM-tested via checks.module-vm); the SystemNix module
    # layers only port/secret/backup/registry concerns. Upstream declares
    # exactly flake-parts + go-nix-helpers + nixpkgs; the two infra inputs
    # follow root, nixpkgs deliberately NOT followed (bank-sync/qmd
    # vendorHash doctrine: upstream's go-modules vendorHash is baked against
    # its own locked nixpkgs — deliberate row in lib/lock-audit.nix).
    reports-system = {
      url = "git+ssh://git@github.com/LarsArtmann/testing?ref=refs/heads/master";
      inputs.flake-parts.follows = "flake-parts";
      inputs.go-nix-helpers.follows = "go-nix-helpers";
    };
    go-nix-helpers = {
      # Was INTERIM `git+file:///home/lars/worktrees/go-nix-helpers-vnfix` -
      # the /vN pseudo-version normalization fix (8c87f26) now lives on the
      # pushed branch `systemnix-vn-version-fix` (public repo, rev verified
      # on GitHub 2026-09-16). Tarball fetch needs no auth (public repo,
      # no deploy key); CI's insteadOf rewrite keeps covering the transitive
      # git+ssh copies. Was pinned to 8c87f265 (systemnix-vn-version-fix
      # branch) until the fix landed on master as c42fd778 ("preserve
      # module-path major in pseudo-version normalization", verified
      # 2026-09-16) — pin dropped per the pin policy; consumer goModules
      # FODs re-verified after the lock move.
      # project-meta consumes go-nix-helpers.flakeModules.go-standard, so this
      # must remain a flake input even though Go libraries are the primary use.
      url = "github:LarsArtmann/go-nix-helpers?ref=master";
    };

    # golangci-lint-auto-configure — auto-configure golangci-lint for Go projects
    # ?ref=master since 2026-10-14 (owner master-tracking directive lifted the
    # same-day rollback pin ddb54527): upstream moved 69 commits past the pin;
    # the goModules vendorHash is probed per lock move and shimmed in
    # lib/lars-packages.nix when stale under the followed nixpkgs graph.
    golangci-lint-auto-configure = {
      # PIN LIFTED 2026-11-11 (templ-API-removal class): upstream tip
      # 41e6ed1 regenerated at templ v0.3.1100 — lock-free probe builds the
      # package green. Floats on ?ref=master per the pin policy; the
      # goModules vendorHash is probed per lock move and shimmed in
      # lib/lars-packages.nix when stale under the followed nixpkgs graph.
      url = "github:LarsArtmann/golangci-lint-auto-configure?ref=master";
    };

    # mr-sync — CLI to keep ~/.mrconfig in sync with GitHub repos
    # NOTE: Go-module replace deps (go-output, go-branded-id, cmdguard) are NOT
    # followed — overriding them changes vendored content and breaks vendorHash.
    # Only build-infra inputs are followed.
    mr-sync = {
      url = "git+ssh://git@github.com/LarsArtmann/mr-sync?ref=refs/heads/master";
    };

    # go-health-dashboard — federated go-health hub (health.home.lan).
    # Consumed for its packages.health-hub buildGoModule output (the flake
    # owns the go_1_27 + GOEXPERIMENT=jsonv2 toolchain wiring).
    go-health-dashboard = {
      # PIN LIFTED 2026-11-14 (owner directive: LarsArtmann inputs are
      # NEVER pinned — fix upstream instead). The same-day rev pin held
      # fix tip 169e946 after caf9970 imported a gitignored internal/env
      # package (global-gitignore footgun, docs/status/
      # 2026-11-14_15-45_health-hub-fix-upstream-pushed-repin-proven.md);
      # origin/master == 169e946 at lift, so the float is rev-identical.
      # Floats on ?ref=master per the pin policy; each float is proven by
      # the §11 vendor-freshness FOD gate.
      url = "github:LarsArtmann/go-health-dashboard?ref=master";
    };

    # io-surface: the I/O surface manifest gate for Go trees. Extracts every
    # I/O call site and checks both directions against a CUE manifest (gate
    # face) or runs manifestless detector rules (lint face). Public repo;
    # ?ref=master per the pin policy. Flakes its own packages.default
    # (go-standard, go_1_27, own baked vendorHash); nixpkgs and
    # go-nix-helpers deliberately NOT followed (FOD stability, cvagent
    # class). Consumed by lars-packages (PATH CLI via base.nix attrValues).
    io-surface = {
      url = "github:LarsArtmann/io-surface?ref=master";
    };

    # erraudit — Error handling pattern analyzer for Go projects
    # (GitHub renamed the repo from hierarchical-errors; the input name and
    # the mkLarsPackages attr follow the new name. 2026-09-17.)
    # ?ref=refs/heads/master since 2026-10-14 (owner master-tracking directive
    # lifted the same-day rollback pin d46cb98): root-nixpkgs FOLLOWER class —
    # upstream's own hash never reproduces under our followed graph, so the
    # goModules vendorHash is shimmed in lib/lars-packages.nix and re-measured
    # on upstream source moves (nix-hash-fix evidence only, never by hand).
    erraudit = {
      url = "git+ssh://git@github.com/LarsArtmann/erraudit?ref=refs/heads/master";
    };

    # BuildFlow — Zero-configuration build automation for Go projects
    buildflow = {
      # Branch-ref governed (pin policy 2026-09-16). LOCK HOLD LIFTED
      # (2026-09-23): the lock holds 5b3483a, where BOTH prior breakers are
      # fixed and PUSHED — the vendorHash (upstream vendorHash.nix = the
      # WIFsGV… "got" hash; `nix build .#buildflow` verified clean in
      # ~/projects/BuildFlow) and the gvafix.* compile break (fixed in the
      # commits after bc999b4). The lars-packages.nix vendorHash shim was
      # dropped in the same change per the hold's own instruction. History:
      # hold began 2026-09-22 at 7e1fbfe (bc999b4 mid-refactor broke COMPILE;
      # root-nixpkgs move re-resolved the FOD graph), interim rollback
      # 2026-09-23 after a lock wave jumped to 48d59fc. Standing discipline:
      # after any `nix flake lock --update-input buildflow`, probe
      # `nix build .#buildflow` before switching, and re-shim ONLY via
      # nix-hash-fix evidence, never by hand.
      url = "git+ssh://git@github.com/LarsArtmann/BuildFlow?ref=refs/heads/master";
    };

    # go-auto-upgrade — Automate Go library upgrades
    # ?ref=master since 2026-09-17: upstream a6d1e65 refreshed the stale
    # vendorHash (FOD + package verified). Bumps flow via
    # `nix flake lock --update-input go-auto-upgrade --refresh`.
    go-auto-upgrade = {
      url = "git+ssh://git@github.com/LarsArtmann/go-auto-upgrade?ref=refs/heads/master";
    };

    # go-structure-linter — Go project structure validator
    go-structure-linter = {
      # INTERIM-ROLLBACK (2026-09-23): the wave re-locked to 721c62a0, whose
      # go.mod floor (1.27.1) exceeds the followed nixpkgs go (1.26.7) — the
      # go-modules FOD dies under GOTOOLCHAIN=local. The lock node was rolled
      # back to 96b6a01f (gen-797-proven). Do NOT update-input until upstream
      # wires go_1_27 (the library-policy three-wiring-points pattern).
      url = "git+ssh://git@github.com/LarsArtmann/go-structure-linter?ref=refs/heads/master";
    };

    # samber-linter — static analyzer detecting health-washing in samber/do v2 containers
    # No goPkgAttr upstream: go-standard auto-selects go_1_27 (go.mod floor
    # 1.27.1, nixpkgs default go is 1.26). GOEXPERIMENT=jsonv2 rides the
    # upstream extraBuildAttrs; vendorHash lives upstream.
    samber-linter = {
      url = "github:LarsArtmann/samber-linter?ref=master";
    };

    # go-cqrs-lite — CQRS/Event-Sourcing library (provides cqrs-lint CLI)
    # Go dep inputs (go-finding, go-output, etc.) are NOT followed — overriding
    # flake=false tarballs changes vendored content and breaks vendorHash.
    go-cqrs-lite = {
      # Was the `cqrs-lint-vendorhash-fix` branch pin (d84e4d6a) — a stale
      # fork of master that CI could only fetch via deploy key. 2026-09-17:
      # master itself carries a FRESHER cqrs-lint vendorHash refresh
      # (0b5813f45, FOD + package verified) and 247 commits of the branch
      # divergence are folded in, so the input rides master again
      # (branch-ref governed per the 2026-09-16 pin policy). git+ssh kept
      # (PRIVATE repo; CI fetches via NIX_DEPLOY_KEY_GO_CQRS_LITE).
      url = "github:LarsArtmann/go-cqrs-lite/master";
    };

    # branching-flow — Error context preservation analyzer
    branching-flow = {
      # Was INTERIM `git+file:///home/lars/projects/branching-flow` - a local
      # path that can never resolve on CI (2026-09-15). Flip condition
      # satisfied: origin/master (7789334) carries 46000f38 (verified via
      # `git merge-base --is-ancestor`). git+ssh fetches on CI via the
      # NIX_DEPLOY_KEY_BRANCHING_FLOW deploy key. Branch-ref governed (pin
      # policy 2026-09-16: ?ref=master as much as possible; the lock holds
      # the exact rev until an explicit update).
      url = "git+ssh://git@github.com/LarsArtmann/branching-flow?ref=refs/heads/master";
    };

    # brandid-lint — BD001/BD003 branded-ID linter CLI (from the PUBLIC
    # go-branded-id repo's flake; named after the package, not the repo,
    # because `go-branded-id` is already taken below by a non-flake source
    # pin). Consumes only `packages.default` (= the CLI; exposed
    # 2026-10-11, replacing CV's hand-built ~/go/bin binary). Branch-ref
    # governed (pin policy 2026-09-16: ?ref=master; the lock holds the
    # exact rev until an explicit update — owner decision 2026-10-11:
    # master-tracking, no version pins).
    brandid-lint = {
      url = "github:LarsArtmann/go-branded-id?ref=master";
    };

    # docs-gates — the docs-health battery gates (freshness / annotate /
    # routing / cadence / strike) as one stdlib-only multi-call binary,
    # extracted from the pbx-artmann fleet 2026-11-03. PUBLIC repo
    # (Artmann-Technologies org) — anonymous github: tarball fetch, no CI
    # auth needed. packages.default = the binary + the five legacy-name
    # wrappers (docs-freshness … docs-strike) that exec it. No FOD ever:
    # upstream vendorHash = null by the stdlib-only contract, so the
    # nixpkgs follow below is unconditionally safe (no toolchain-skew
    # re-hash exposure). Branch-ref governed (pin policy 2026-09-16:
    # ?ref=main; the lock holds the exact rev until an explicit update).
    docs-gates = {
      url = "github:Artmann-Technologies/docs-gates?ref=main";
    };

    # art-dupl — Code duplication detector
    art-dupl = {
      # Pinned to the fork-branch rev that carries the vendorHash refresh.
      # Was INTERIM `git+file:///home/lars/projects/art-dupl` — a local-path
      # input that made EVERY CI eval fail (`Git repository ... does not
      # exist`: flake-check VM tests + go-deps-audit input evals, 2026-09-15).
      # The flip condition (fork branch pushes 9c370324) is satisfied:
      # origin/fork contains it. `git+https` with an explicit fork ref
      # fetches in CI and stays lock-governed (pin policy 2026-09-16:
      # branch refs over rev pins; the lock holds the exact rev until an
      # explicit update). (A bare `github:<rev>` URL failed
      # to lock: nix's tarball-to-git-tree import dies with a libgit2
      # tree-builder error on this repo - the real git+https clone path
      # handles it, and the locked narHash is byte-identical to the old
      # local pin, so no consumer hash churn.)
      url = "git+https://github.com/LarsArtmann/art-dupl?ref=refs/heads/fork";
    };

    # art-dupl raw source — consumed transitively by dnsblockd (follows this input)
    art-dupl-src = {
      url = "github:LarsArtmann/art-dupl";
      flake = false;
    };

    # go-commit — Conventional commit helper (consumed by PMA via mkPreparedSource).
    go-commit = {
      url = "git+ssh://git@github.com/LarsArtmann/go-commit?ref=refs/heads/master";
      flake = false;
    };

    # projects-management-automation — CLI for managing multiple projects with workflow automation
    # nixpkgs / go-commit / go-nix-helpers deliberately NOT followed
    # (DiscordSync + bank-sync + qmd precedents): PMA's vendorHash was
    # validated against ITS own lock — a different mkPreparedSource (helper
    # version), go-commit rev, or nixpkgs go changes the vendored module set
    # and breaks the go-modules FOD hash (hit live 2026-08-27: go-commit
    # master moved past PMA's own pin under the old follows wiring).
    # PMA must consume its own locked build environment.
    projects-management-automation = {
      # ?ref=master since 2026-09-17: upstream 4b634211 refreshed the stale
      # vendorHash (FOD + package verified, PMA's own lock). Bumps flow via
      # `nix flake lock --update-input projects-management-automation --refresh`.
      url = "git+ssh://git@github.com/LarsArtmann/projects-management-automation?ref=refs/heads/master";
    };

    # project-discovery-daemon — standalone discovery daemon owning
    # /run/project-discovery/daemon.sock (flipped from PMA's co-located
    # embedded daemon 2026-09-07). Must be at a rev that supports
    # PROJECT_DISCOVERY_SEARCH_PATHS and PROJECT_DISCOVERY_SOCKET_MODE.
    project-discovery-daemon = {
      # UNPINNED 2026-11-03 night: the fix landed on origin/master (a6dd6a3,
      # pushed) — pin synced to go-daemon v0.4.0 (0a5d806f), vendorHash
      # re-baked, pdd's own FOD build green first-hand. History: the pin was
      # restored 2026-11-03 after a corrected, source-verified diagnosis —
      # the recorded cause ("symbol only in godmn's unpublished tree") was
      # WRONG; ReadNotifyCounters is published in go-daemon v0.4.0 (tagged
      # 2026-10-03). The real defect: pdd's OWN flake.nix pinned its
      # go-daemon input at 138ce86e (v0.3.0-era, predates notify.go) while
      # go.mod required v0.4.0 — mkPreparedSource's replace vendored the
      # stale tree, so the FOD compiled against code without the symbol
      # (the two-graphs trap).
      url = "git+ssh://git@github.com/LarsArtmann/project-discovery-daemon?ref=refs/heads/master";
    };

    # project-dependency-graph — depgraph CLI: renders the LarsArtmann Go
    # monorepo dependency graph (D2/HTML/JSON/…) and answers who-uses/why/
    # update-plan/release-suggestions queries. PRIVATE repo → git+ssh
    # (deploy-key recipe; see docs/agents/go-ecosystem.md). nixpkgs and
    # go-nix-helpers deliberately NOT followed (discordsync/bank-sync
    # precedent): the vendorHash is validated against upstream's OWN lock —
    # following re-tools the FOD under SystemNix's nixpkgs and re-hashes it
    # on every root-nixpkgs bump (the 2026-10-05 a7868a7 wave class).
    project-dependency-graph = {
      # PIN LIFTED 2026-11-11 (templ-API-removal class + cmdguard/v5 wiring):
      # the daemon dep bump moved go.mod to cmdguard/v5 while the flake deps
      # map still served v4 (private module without replace) — fixed upstream
      # 6b80811f; the templ-1100 regen + vendorHash rode the same wave.
      # Lock-free probe green at 05e5b1ae. Floats on ?ref=refs/heads/master;
      # bumps flow via `nix flake lock --update-input project-dependency-graph
      # --refresh`.
      url = "git+ssh://git@github.com/LarsArtmann/project-dependency-graph?ref=refs/heads/master";
    };

    # project-meta — Per-project metadata management CLI
    # git+file INTERIM (2026-11-24, go-taskqueue precedent): upstream tip
    # 1e35099 (first go-verdict consumer) shipped without the flake
    # input/deps-map row, so mkPreparedSource fails private-dep validation;
    # fixed locally at 52c248e but the owner push is pending. Flip back to
    # git+ssh://git@github.com/LarsArtmann/project-meta?ref=refs/heads/master
    # after the push lands and re-float.
    project-meta = {
      url = "git+file:///home/lars/projects/project-meta";
    };

    # Overview — local project dashboard (discovers and browses git repos via web UI)
    # ALWAYS LATEST (owner directive 2026-10-25). The 2026-10-23 rev pin
    # was collateral: the `NewAttributeExpression` break came from the
    # templ GENERATOR being forced in via `templ-cli.follows` above, while
    # the 5 commits past that rev touched only CI config, docs, indirect
    # go.mod bumps, module.nix and vendorHash.nix — no .templ source.
    # overview now consumes its own templ-cli pin (v0.3.1070 tag).
    overview = {
      # PIN LIFTED 2026-11-11 (private-dep wiring gap + generator parity):
      # the dedup/v4 indirect require is wired in publicDeps (635f832d), the
      # Nix-side templ-cli generator bumped to the go.mod's v0.3.1100 (the
      # nixpkgs generator emitted calls to the deleted ResolveAttributeValue
      # APIs), stale app.css rebuilt, vendorHash re-probed — lock-free probe
      # green at f90c9a73. Floats on ?ref=refs/heads/master; bumps flow via
      # `nix flake lock --update-input overview --refresh`.
      # git+file INTERIM (2026-11-24, project-meta/go-taskqueue precedent):
      # under the 2786a2a nixpkgs root the extraBuildAttrs asset preBuild
      # leaked store paths into the vendor FOD ("fixed-output derivations
      # must not reference store paths"); guarded locally pending owner
      # push. FLIPPED BACK 2026-11-24 20:1x (the push landed: eb9ed8dc
      # "invert the goModules guard (set in MAIN build, absent in FOD)"
      # carries the FOD guard + the pdd sdk float + the re-pinned
      # vendorHash.nix; first-hand keep-going probes in
      # ~/.cache/keepgoing{3,4}.log during the ai-meter viewer deploy wave).
      url = "git+ssh://git@github.com/LarsArtmann/overview?ref=refs/heads/master";
    };

    # DiscordSync — Continuous Discord backup with Turso cloud sync
    # Branch-ref governed (pin policy 2026-09-16): flake.nix tracks
    # ?ref=master, flake.lock holds the exact rev — df1a2bf0 (2026-09-17:
    # first master-head lift since the c0604e46 pin era; upstream's
    # vendorHashes were refreshed IN DiscordSync df1a2bf0 after the
    # post-pin churn left BOTH goModules FODs stale, +131 commits incl. a
    # new ADDITIVE nixos-module option tursoSyncMonthlyBudgetBytes,
    # default 2.5 GB/month sync breaker). Bumps flow via
    # `nix flake lock --update-input discordsync --refresh` — the
    # --refresh is LOAD-BEARING after ref-ahead pushes: the nix daemon
    # serves the stale ref→rev resolution from its in-memory fetch cache
    # (a sudo daemon restart also clears it; --refresh is the no-sudo
    # path, verified 2026-09-17). Known upstream gap: packages.cqrs-lint
    # fails AFTER its FOD ("updates to go.mod needed" — go-cqrs-lite cmd
    # module drift); SystemNix consumes only packages.default, green.
    discordsync = {
      # PIN LIFTED 2026-11-11 (templ-API-removal class, fixed UPSTREAM at tip):
      # the disgo v0.20 CacheGuild seeding migration (2a3613e9), the
      # templ-cli build generator pinned at go.mod's v0.3.1100 (nixpkgs'
      # stale generator emitted calls to the deleted APIs), catalog bumped
      # to the regenerated v4.14.0, templ-components deps map at the
      # v1.27.0 tag rev, go-cqrs-lite tree at a master rev covering the
      # post-restructure /v4 dirs — remote probe green at 79e622ab. Floats
      # on ?ref=refs/heads/master; bumps flow via
      # `nix flake lock --update-input discordsync --refresh` — the
      # --refresh is LOAD-BEARING after ref-ahead pushes (daemon fetch
      # cache; see 2026-09-17).
      # RE-PINNED 2026-11-12 (LOCK-HELD pin, the media-atlas pattern — the
      # URL stays branch-tracked and the LOCKED REV holds the pin): the
      # 15:57-16:03-era graph proved c471b7ee green (proof2); the daemon's
      # 16:20 re-lock floated to 0cff4484 whose checkPhase fails upstream's
      # own config_view_wire_test in-sandbox (proof5-final.log builder
      # failure, NOT a vendorHash class). This is the 2026-10-23
      # rollback-set pattern: hold the last build-proven rev in the lock.
      # LIFT: a deliberate re-lock (`nix flake lock --update-input
      # discordsync --refresh`) once upstream 0cff4484+ passes its own
      # checkPhase in the sandbox.
      url = "git+ssh://git@github.com/LarsArtmann/DiscordSync?ref=refs/heads/master";
    };

    # media-atlas — the MediaAtlas federation hub (`atlas` binary, repo
    # ~/projects/media-atlas): one semantic map over Immich + the DiscordSync
    # archive (v0.1 plan). Forgejo-primary since 2026-10-28 — the GitHub twin
    # is the push mirror the fleet fetches over (nsfw-classifier pattern).
    # Branch-tracked with the PIN HELD BY THE LOCK (discordsync pattern):
    # the repo's auto-commit daemon lands commits continuously, so ref-track
    # + deliberate re-lock at deploy time beats a ?rev= pin (which the
    # flake-input-pin-audit would require an allowlist row for). The locked
    # rev rode the 2026-10-29 toplevel proof green (docs/status/
    # 2026-10-29_18-56_lock-float-wave-unblock-*); the v0.1 deploy re-locks
    # (to the tag). Committed vendor/ tree, so no GOPRIVATE fetch setup is
    # needed in the sandbox.
    media-atlas = {
      url = "git+ssh://git@github.com/LarsArtmann/media-atlas?ref=refs/heads/master";
      # Sole upstream dep (attr-form nixpkgs url) — eval-only here (the
      # package builds from the committed vendor tree), always safe to
      # follow the root pin (infra-follows lock-audit rule).
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # nix-email — Declarative mail stack (Stalwart + DMARC monitoring).
    # Consumed via the upstream-flake pattern (like inboxclean/discordsync):
    # flake.nixosModules.default wraps nixpkgs services.stalwart +
    # services.parsedmarc; the consumer wrapper here layers sops secrets,
    # onFailure routing, the integration-registry entry and backup
    # freshness checks (modules/nixos/services/nix-email.nix).
    #
    # nixpkgs.follows is REQUIRED, not just convenient: the wrapper is
    # eval-verified against OUR nixpkgs services.stalwart module by
    # checks.nix-email-contract on every flake check — follows forces our
    # pin even when upstream's own lock trails it, so the contract test
    # (not a shared rev) is the compat doctrine now. Upstream master has
    # its own CI + stalwart/relay/parsedmarc E2E suites since v0.3.0.
    nix-email = {
      url = "github:LarsArtmann/nix-email";
    };

    # vision-review-agent — visionreviewd, the event-sourced UI review daemon
    # (returned 2026-09-22 after the 2026-09-15 dormant-integration removal;
    # this time enabled on evo-x2, pointed at llama-vlm's e4b endpoint)
    vision-review-agent = {
      # UNPINNED 2026-11-03: upstream restored the go.mod floor to 1.27.2
      # (59cc272), fitting our pinned nixpkgs toolchain (fe13242, go 1.27.2
      # under GOTOOLCHAIN=local); pin 8cbb0ec9 dropped, probe build green,
      # toplevel proof green same day.
      url = "github:LarsArtmann/vision-review-agent";
    };

    # md-go-validator — Validate code blocks embedded in Markdown/MDX docs
    # Was INTERIM-pinned to 5b72f894 (2026-09-13 vendorHash wave); master
    # verified BUILDABLE at HEAD 2026-09-16 (goModules FOD probe passed) —
    # pin dropped per the pin policy (?ref=master everywhere possible).
    md-go-validator = {
      url = "github:LarsArtmann/md-go-validator?ref=master";
    };

    # browser-history — Browser history intelligence server (CQRS/ES, WebAuthn)
    # Branch-ref governed (pin policy 2026-09-16): master-follower with an
    # explicit lock update per bump (deployed == lock verified live
    # 2026-10-15 at fff6034). Probe the go-modules FOD at the target rev
    # before relocking (vendorHash lives upstream in vendorHash.nix; fix
    # stale hashes there via buildflow nix-hash-fix, never hand-paste) —
    # docs/agents/go-ecosystem.md probe protocol.
    browser-history = {
      # PIN LIFTED 2026-11-02 17:0x: the 15:28 doctor-series split push that
      # forced the 60822a9 rev-pin healed — the full F2-F7 series landed on
      # origin/master (e506008..c6bcfab: doctor, health registry, metrics,
      # summary-key widening, webhook, event catalog) and the input floats
      # on upstream master again.
      url = "git+ssh://git@github.com/LarsArtmann/browser-history?ref=refs/heads/master";
    };

    # CV — resume generator + career pipeline server (PRIVATE repo: git+ssh).
    # No follows on purpose (discordsync precedent): CV's vendorHash was
    # validated against its own locked nixpkgs/go-nix-helpers — and CV builds
    # its own go 1.26.6 from the go.dev tarball (nixpkgs has 1.26.5 while the
    # go.mod floor is 1.26.6), so it must consume its own build environment.
    cv = {
      # PIN LIFTED 2026-11-14 (owner directive: LarsArtmann inputs are
      # NEVER pinned — fix upstream). The round-3 pin's two blockers both
      # landed upstream (fix 4ae2d928b + vendorHash re-bake e85a847d3): (a) the prepared-source g-c-s pin
      # derefs the v0.4.3 tag (cb8dea55, templ-1100 wave) matching the
      # go.mod require — the v0.3.1-era tree's generated templates called
      # templ.JoinURLErrs/ResolveAttributeValue, deleted in templ 0.3.1100;
      # (b) go.sum tidied (174 module-graph-restore lines dropped that
      # tripped the fail-closed FOD guard); vendorHash re-baked via the
      # repo's own refresh-vendor-hash (yh2mTzRPtC…, vendor-hash check +
      # package build green first-hand). Runtime note carried from the
      # lifted pin: the cv-server boot-rehydration SIGSEGV loop is
      # REV-INDEPENDENT (nil-guard + chunked rehydration fix stays the
      # upstream cure; tracked in the cv repo's TODO). Floats on
      # ?ref=refs/heads/master per the pin policy.
      url = "git+ssh://git@github.com/LarsArtmann/CV?ref=refs/heads/master";
    };

    # Kith CRM — LarsArtmann's own event-sourced CRM (PRIVATE repo:
    # git+ssh, cv pattern). Builds Go 1.27 via its own go-nix-helpers lock
    # (go.mod floor 1.27.1), so NO nixpkgs follows — it must consume its
    # own build environment. Consumed by modules/nixos/services/crm.nix
    # (services.crm-server unit); the CV syncer targets its REST surface.
    # FLOATS ON MASTER since 2026-11-13 (owner directive: always latest).
    # The pin era is over: master-tracking is safe now because crm's own
    # vendorHash.nix bakes the correct hash (proven from c626704 onward —
    # consecutive roll probes build green with NO consumer-side override),
    # so the "vendorHash treadmill" that motivated the 10-14 policy pin no
    # longer exists. Non-follower class (own go-nix-helpers/nixpkgs lock):
    # bumps flow via `nix flake lock --update-input crm --refresh`; a stale
    # upstream-baked hash surfaces as a deploy-time FOD mismatch and gets
    # fixed upstream (house doctrine), never via a consumer shim.
    # ROLLBACK REPLAY 2026-11-18 FOD-storm session: lock re-floated to tip
    # b3b1382 (pin-convergence wave2, templ files untouched since 4bdc3c2)
    # which still carries the 3 dead-API calls (templ.ResolveAttributeValue /
    # templ.JoinURLErrs deleted in templ 0.3.1100) — the 11-04 session's
    # forensics stand. Lock rolled BACK to b7f8615 (the RUNNING binary's rev,
    # 0 dead calls, byte-identical store path = zero rebuild) until upstream
    # regenerates the templ files (push-gated row, docs/todo/upstream.md).
    crm = {
      # Pin history (compressed): 197bdf1 (2026-11-06 templ-API hard pin) →
      # f2d1726 → e383ba9 → 9d96dad (login auto-forward) → 98cd15c
      # (2026-11-13 funnel plan). Every roll probe-built green, the 98cd15c
      # roll with a FULL lock-free package build and no override. The pin is
      # dropped: within hours master had moved to f6ccd43 (also probed
      # green) — the rev pin was only ever buying staleness.
      # LOCK ROLLBACK 2026-11-18 (deploy session, cv interim-rollback
      # precedent): master regressed — 4bdc3c2 ("enable templ-freshness
      # gate" C9 wave, 2026-11-17) reintroduced PRE-templ-1100 generated
      # files (companies_templ.go calls templ.JoinURLErrs/
      # ResolveAttributeValue, deleted in templ 0.3.1100) while go.mod
      # still requires v0.3.1100 → kith-crm compile-broken at 4bdc3c2 AND
      # tip b3b1382 (tip only adds pin-convergence commits; the *_templ.go
      # files are untouched). First-hand: deploy toplevel build died in
      # buildPhase, "undefined: templ.ResolveAttributeValue". Lock rolled
      # BACK to b7f8615 (revCount 1344, the gen-1012-running rev — its
      # generated files carry ZERO dead-API calls; narHash from lock
      # history 0f6af1a46). Re-float when upstream regenerates its templ
      # files for 0.3.1100 (their freshness gate should force it).
      # UPDATE 2026-12: re-floated - lock rolled b7f8615 -> 20ca839f
      # (DeriveDeployment compile fix) -> c9e60ab -> bd1c8c4 -> fbc165c
      # -> 97e646f5. bd1c8c4 (2026-12-05 15:37) set extraMeta.license =
      # unfree while its own perSystem nixpkgs instance (already
      # re-instantiated for the templ pin) carried no config.allowUnfree
      # -> every consumer's eval died in nixpkgs check-meta ("unfree
      # license"); NO consumer escape exists in pure eval (--option
      # allow-unfree no-op, NIXPKGS_ALLOW_UNFREE unread). FIXED
      # upstream at 97e646f by adding config.allowUnfree = true to
      # that instance; 97e646f5 is the first buildable rev since
      # bd1c8c4 (fbc165c last unbuildable). DURABLE RULE: a LarsArtmann
      # crate that declares an unfree extraMeta.license MUST
      # instantiate its OWN nixpkgs with config.allowUnfree = true; a
      # consumer cannot grant that in pure eval - the fix belongs upstream.
      url = "git+ssh://git@github.com/LarsArtmann/crm?ref=refs/heads/master";
    };

    # DankMaterialShell — Quickshell-based desktop shell (Niri + Hyprland)
    # Brings quickshell transitively — no separate quickshell input needed
    # ALWAYS LATEST (owner directive 2026-10-25). Upstream v2.0.0 is the
    # "Dux Shell" rebrand: qml-common moves to duxlabs-dev/dux-qml-common,
    # DankCommon -> DCommon, desktop IDs com.danklinux.dms.* ->
    # dev.duxlabs.shell.*; the derivation keeps pname=dms-shell, cmd/dms,
    # and the share/quickshell/dms layout, so lib.patchDms + the
    # Weather.qml recolor anchors still apply (their grep guards prove it).
    # 4a87e822 above was the v1.6.3 tag commit; homeModules.niri and
    # homeModules.dank-material-shell keep their names in 2.x.
    # Bump-verify: nix build .#dms-shell --no-link, then a fresh-session HM
    # module check (imports in platforms/nixos/desktop/quickshell.nix).
    dankMaterialShell = {
      url = "github:AvengeMedia/DankMaterialShell?ref=master";
    };

    # dms-paste — PasteBot-style paste workflow for DMS (snippets launcher
    # plugin + clipboard-parity settings + clipboard-modal patcher).
    # Extracted from this tree 2026-10-16 (was pkgs/dms-plugins/
    # systemnix-snippets + the clipboard legs of quickshell.nix's package
    # override). Consumed via homeModules.dms-paste + lib.patchDms.
    dms-paste = {
      url = "github:LarsArtmann/dms-paste";
    };

    # herdr — Agent multiplexer for the terminal (runs multiple AI coding agents with real panes)
    herdr = {
      url = "github:ogulcancelik/herdr";
    };

    # modloc — per-module (nearest go.mod / Cargo.toml) lines-of-code
    # counter. The Go CLI extracted from nixos-modules on 2026-11-26
    # (github:LarsArtmann/modloc); imports its nixosModules.modloc on
    # evo-x2. Floats on master like the other LarsArtmann flakes.
    modloc = {
      url = "github:LarsArtmann/modloc";
    };

    # nixos-modules — the LarsArtmann NixOS module collection (pattern
    # modules, eval-time audit gates, the systemd hardening lib spine).
    # Extracted from this tree 2026-11-11 (plan: docs/planning/
    # 2026-11-10_05-07_SUPERB-nixos-module-collection-extraction.md). First
    # consumer: services/wifi-failover.nix (delegation layer). Floats on
    # master like the other LarsArtmann flakes; probe-before-lock applies.
    nixos-modules = {
      url = "github:LarsArtmann/nixos-modules";
    };

    # rust-overlay — herdr's Rust toolchain provider. Declared as a root
    # input purely to pin herdr's transitive resolve (see herdr block) at a
    # rev with the stdenv.hostPlatform.* migration.
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
    };

    # go-humanize-linter — AST linter detecting hand-rolled reimplementations of go-humanize
    # Go dep inputs (go-finding, go-linter-sdk, go-error-family) are NOT followed —
    # they are flake=false git+ssh inputs fetched by the upstream flake itself.
    go-humanize-linter = {
      url = "github:LarsArtmann/go-humanize-linter?ref=main";
    };

    # hardware-identity: the `hwid` CLI, this machine's composite hardware
    # fingerprint (github:LarsArtmann/hardware-identity). On the system PATH
    # of every host (owner, 2026-12-19: "all my computers"; in tree since
    # 2026-12-20, live on a host at its next deploy): evo-x2 and
    # darwin take it from lib/lars-packages.nix, rpi3-dns, kaby and
    # broadwell list it in systems/, and tests/test-hardware-identity-config.nix
    # reads it back from every evaluated configuration. PRIVATE repo
    # (git+ssh). Floats on upstream master, never pinned (owner doctrine
    # 2026-11-14). The package is `packages.<system>.hwid`; `default` is the
    # devShell. browser-history keeps its own rev-pinned copy of this input
    # for its agent module and monitor365 a non-flake tag pin: both are the
    # consumers' pins, so neither is followed onto this one.
    hardware-identity = {
      url = "git+ssh://git@github.com/LarsArtmann/hardware-identity?ref=refs/heads/master";
    };

    # lead-engine: the sales-lead engine (github:LarsArtmann/lead-engine),
    # an event-sourced Go CLI that turns google-domain-detector findings
    # into qualified CRM leads. PRIVATE repo (git+ssh); floats on upstream
    # master, never pinned (owner doctrine 2026-11-14). Input only for now:
    # no module, package list or registry entry consumes it yet. Upstream
    # declares flake-parts, go-nix-helpers, buildflow, nixpkgs and
    # stack-selection (github:LarsArtmann/SKILLS, flake = false; no root
    # input here, so it keeps a node of its own). The build infra root
    # holds follows root: flake-parts (eval-only), go-nix-helpers (same rev
    # and narHash as root's node at declaration) and buildflow (onto the
    # newer root rev; its overlay adds two lazy attributes and the binary
    # is devShell-only). nixpkgs deliberately NOT followed (summit-planner,
    # storbi, reports-system precedent): go-standard bakes the vendorHash
    # under upstream's own locked nixpkgs, and following would re-tool the
    # go-modules FOD on every root-nixpkgs bump; see the
    # lead-engine.nixpkgs deliberate row in lib/lock-audit.nix. Probe at
    # declaration (2026-12-26): the package builds green at 900dc9a7 under
    # its own lock.
    lead-engine = {
      url = "git+ssh://git@github.com/LarsArtmann/lead-engine?ref=refs/heads/master";
      inputs.flake-parts.follows = "flake-parts";
      inputs.go-nix-helpers.follows = "go-nix-helpers";
      inputs.buildflow.follows = "buildflow";
    };

    # git-hooks.nix + flake-compat — root inputs declared SOLELY to own the
    # shared pin for the infra-follows group (2026-10-08 collapse of 5×
    # git-hooks + 7× flake-compat duplicate lock nodes; rust-overlay
    # precedent: never consumed by any output directly). FLOATING
    # (?ref=master, owner decision 2026-10-08 — the pin-policy default):
    # both currently lock exactly the rev every consumer already shared
    # (verified: 1 distinct rev + 1 narHash per group), so the collapse is
    # a no-op build-wise, but a lock wave MAY move them. A git-hooks move
    # changes 5 repos' pre-commit evals (bank-sync, inboxclean,
    # library-policy, overview, project-meta) — run `nix flake check
    # --no-build --all-systems` after any wave that touches them;
    # flake-compat is tarball-only (flake = false, safe).
    git-hooks.url = "github:cachix/git-hooks.nix?ref=master";
    flake-compat = {
      url = "github:NixOS/flake-compat?ref=master";
      flake = false;
    };

    # Infra follows (2026-10-02 lock dedup): Nix locks one node per
    # input-graph PATH, so every consumer that declared flake-parts /
    # treefmt-nix / systems / nixpkgs without a follows pin carried its own
    # duplicate lock copy (421 lock nodes for 235 unique revs). These
    # attrpath follows collapse them onto the root pins; the list is
    # DATA-DERIVED from the lock graph (docs/planning/
    # 2026-10-02_09-47_flake-lock-infra-dedup.md) and lib/lock-audit.nix
    # fails eval if a NEW unfollowed edge appears — extend this group (or
    # allowlist it in the audit), never hand-pin around it.
    # RULES (docs/agents/nix-flakes.md "Infra follows"):
    # - Eval-only deps (flake-parts, treefmt-nix, systems, flake-utils,
    #   flake-compat, git-hooks) are always safe to follow — they never enter
    #   FOD hashes. flake-compat/git-hooks joined the guarded set 2026-10-08
    #   (root-promoted at the consumers' shared revs; see the input blocks
    #   above).
    # - nixpkgs follows change the consumer's build env: papdashboard is the
    #   only real rev flip below; go-nix-helpers/projects-management-automation
    #   copies already sat at the root rev (pure alias collapse). Deliberate
    #   non-follows: qmd nixpkgs (bun nodeModules FOD), discordsync nixpkgs
    #   (FOD cache-hit rollback 2026-09-23), templ nixpkgs (go-modules FOD
    #   env, root-promoted 2026-10-14), crm nixpkgs (same rev as root
    #   today; flip pending the crm follows [decision], docs/todo/upstream.md).
    # - NEVER follow Go MODULE tarballs (go-*) INTO Go tool flakes: that
    #   changes vendored module content and breaks vendorHash FODs
    #   (2026-08-25 got-hash drift class). The helper itself is the one
    #   sanctioned exception for LarsArtmann tools (NAR-hash MUST-rule,
    #   docs/agents/nix-flakes.md) — bank-sync rides it under the got-hash
    #   protocol; the go-nix-helpers line below follows NIXPKGS INTO the
    #   helper flake (eval-only for its lib), not the helper into tools.
    # The promoted git-hooks input needs its OWN nested edges followed too:
    # without these, a re-lock un-follows them (git-hooks locks its own
    # nixpkgs-unstable pin + a floating flake-compat copy — verified in the
    # 2026-10-08 worktree canonicalization pass).
    git-hooks.inputs.nixpkgs.follows = "nixpkgs";
    git-hooks.inputs.flake-compat.follows = "flake-compat";
    emeet-pixyd.inputs.flake-parts.follows = "flake-parts";
    emeet-pixyd.inputs.treefmt-nix.follows = "treefmt-nix";
    # bank-sync follows the helper onto the root node (2026-10-08, owner
    # option a): its own lock node had moved in lockstep with root's
    # through 3 rev waves with builds green each time (ad423c8f,
    # content-identical), so this makes the lockstep structural. Helper
    # bumps may re-hash bank-sync's FOD — got-hash protocol (probe at rev,
    # paste upstream, re-lock); that protocol covers the 2026-08-18
    # mismatch class.
    bank-sync.inputs.go-nix-helpers.follows = "go-nix-helpers";
    bank-sync.inputs.git-hooks.follows = "git-hooks";
    buildflow.inputs.flake-parts.follows = "flake-parts";
    cv.inputs.flake-parts.follows = "flake-parts";
    cv.inputs.treefmt-nix.follows = "treefmt-nix";
    # cv's own nixpkgs pin sat at the SAME rev as root nixpkgs (verified
    # 2026-10-02 before following) — no-op build-wise, keeps the lock-audit
    # dedup honest when a re-lock re-resolves cv's transitive inputs.
    cv.inputs.nixpkgs.follows = "nixpkgs";
    # crm has no direct treefmt-nix input (it arrives nested under its
    # pinned go-nix-helpers); flake-parts is its only direct infra edge.
    crm.inputs.flake-parts.follows = "flake-parts";
    crush-config.inputs.treefmt-nix.follows = "treefmt-nix";
    # branching-flow — the 2026-11-19 a3dd18dc lock-hold (floated rev had
    # in-tree vendor/ stale against its own go.mod replaces, unfixable by
    # vendorHash) is OBSOLETE: upstream removed every replace directive
    # (verified 0 replaces at 97b26665, real baked vendorHash WtJPKd3OV);
    # the 11-24 00:52 float re-floated to 97b26665. Its treefmt-nix input
    # is also gone upstream — the old follows line here warned
    # "override for a non-existent input 'treefmt-nix'" on every nix
    # invocation; removed 2026-11-24.
    dankMaterialShell.inputs.flake-compat.follows = "flake-compat";
    dms-paste.inputs.nixpkgs.follows = "nixpkgs";
    dms-paste.inputs.treefmt-nix.follows = "treefmt-nix";
    erraudit.inputs.flake-parts.follows = "flake-parts";
    # audiblesync declares nixpkgs + flake-parts + go-nix-helpers; upstream
    # dropped flake-utils, so the old follow line here warned "override for a
    # non-existent input 'flake-utils'" on every nix invocation (removed
    # 2026-11-27). All three edges follow so the input adds ZERO root lock
    # nodes; treefmt-nix arrives NESTED under its go-nix-helpers copy
    # (journal/papdashboard precedent — a flat override warns and leaves the
    # real edge unfollowed).
    audiblesync.inputs.nixpkgs.follows = "nixpkgs";
    audiblesync.inputs.flake-parts.follows = "flake-parts";
    audiblesync.inputs.go-nix-helpers.inputs.treefmt-nix.follows = "treefmt-nix";
    go-auto-upgrade.inputs.flake-parts.follows = "flake-parts";
    # go-hotspot: eval-only dep follows (nixpkgs deliberately NOT followed —
    # FOD-governing, see the deliberate table in lib/lock-audit.nix). No
    # flake-compat edge exists upstream, so overriding one warns.
    go-hotspot.inputs.flake-utils.follows = "flake-utils";
    go-nix-helpers.inputs.flake-parts.follows = "flake-parts";
    go-nix-helpers.inputs.treefmt-nix.follows = "treefmt-nix";
    go-nix-helpers.inputs.nixpkgs.follows = "nixpkgs";
    ai-meter.inputs.nixpkgs.follows = "nixpkgs";
    ai-meter.inputs.treefmt-nix.follows = "treefmt-nix";
    quotaboard.inputs.nixpkgs.follows = "nixpkgs";
    quotaboard.inputs.treefmt-nix.follows = "treefmt-nix";
    go-structure-linter.inputs.flake-parts.follows = "flake-parts";
    go-taskqueue.inputs.flake-parts.follows = "flake-parts";
    golangci-lint-auto-configure.inputs.flake-parts.follows = "flake-parts";
    io-surface.inputs.flake-parts.follows = "flake-parts";
    inboxclean.inputs.flake-parts.follows = "flake-parts";
    inboxclean.inputs.treefmt-nix.follows = "treefmt-nix";
    inboxclean.inputs.git-hooks.follows = "git-hooks";
    library-policy.inputs.git-hooks.follows = "git-hooks";
    index.inputs.flake-parts.follows = "flake-parts";
    journal.inputs.flake-parts.follows = "flake-parts";
    # journal's nested go-paperless node is a LOCAL file:// path in
    # journal's own lock — follow the github remote instead (see the
    # go-paperless input block above).
    journal.inputs.go-paperless.follows = "go-paperless";
    # journal nixpkgs deliberately NOT followed (FOD-governing go
    # toolchain — deliberate table entry in lib/lock-audit.nix). Deep
    # treefmt copy via its own go-nix-helpers pin (eval-only dep).
    monitor365.inputs.flake-parts.follows = "flake-parts";
    monitor365.inputs.treefmt-nix.follows = "treefmt-nix";
    nsfw-classifier.inputs.flake-parts.follows = "flake-parts";
    nsfw-classifier.inputs.nixpkgs.follows = "nixpkgs";
    nsfw-classifier.inputs.treefmt-nix.follows = "treefmt-nix";
    # treefmt-nix also arrives NESTED under nsfw-classifier's own go-nix-helpers
    # (eval-only dep — the journal.inputs.go-nix-helpers precedent).
    # offline-banner is module-only consumption for this flake (eval-safe,
    # no FOD builds ride its inputs) — both edges follow root.
    offline-banner.inputs.nixpkgs.follows = "nixpkgs";
    offline-banner.inputs.treefmt-nix.follows = "treefmt-nix";
    papdashboard.inputs.flake-parts.follows = "flake-parts";
    # treefmt-nix arrives NESTED under papdashboard's own go-nix-helpers
    # pin (no direct input — the flat line here was a no-op override that
    # left the real edge unfollowed and lock-audit red, 2026-10-23;
    # journal.inputs.go-nix-helpers.inputs.treefmt-nix is the precedent).
    papdashboard.inputs.nixpkgs.follows = "nixpkgs";
    overview.inputs.git-hooks.follows = "git-hooks";
    project-meta.inputs.git-hooks.follows = "git-hooks";
    projects-management-automation.inputs.nixpkgs.follows = "nixpkgs";
    samber-linter.inputs.flake-parts.follows = "flake-parts";
    qmd.inputs.flake-utils.follows = "flake-utils";
    storage-collector.inputs.flake-parts.follows = "flake-parts";
    superfile.inputs.flake-compat.follows = "flake-compat";
    todo-list-ai.inputs.flake-parts.follows = "flake-parts";
    todo-list-ai.inputs.treefmt-nix.follows = "treefmt-nix";
    art-dupl.inputs.nixpkgs.follows = "nixpkgs";
    # 2026-10-14: art-dupl's own flake-parts copy (same rev as root — pure
    # alias collapse) and treefmt-nix copy (eval-only dep; moves 4cfe8d70
    # onto root's 0d6d7390) deduped — these survived two dedup passes
    # because the lock-audit's old isAlias matched root input NAMES, not
    # the node keys root actually resolves to.
    art-dupl.inputs.flake-parts.follows = "flake-parts";
    art-dupl.inputs.treefmt-nix.follows = "treefmt-nix";
    # nsfw-classifier's transitive art-dupl copy evolved to its own lock
    # node when nsfw-classifier floated and re-locked art-dupl's
    # treefmt-nix at 0d6d7390 — pin the nested copy to the root input.
    nsfw-classifier.inputs.art-dupl.inputs.treefmt-nix.follows = "treefmt-nix";
    bank-sync.inputs.flake-parts.follows = "flake-parts";
    bank-sync.inputs.nixpkgs.follows = "nixpkgs";
    bank-sync.inputs.treefmt-nix.follows = "treefmt-nix";
    branching-flow.inputs.flake-parts.follows = "flake-parts";
    branching-flow.inputs.go-nix-helpers.follows = "go-nix-helpers";
    branching-flow.inputs.nixpkgs.follows = "nixpkgs";
    browser-history.inputs.flake-parts.follows = "flake-parts";
    browser-history.inputs.go-nix-helpers.follows = "go-nix-helpers";
    browser-history.inputs.nixpkgs.follows = "nixpkgs";
    browser-history.inputs.treefmt-nix.follows = "treefmt-nix";
    buildflow.inputs.go-nix-helpers.follows = "go-nix-helpers";
    buildflow.inputs.nixpkgs.follows = "nixpkgs";
    # crm pins its own go-nix-helpers (lock node go-nix-helpers_2,
    # e8075ef8) which predates go-standard's proxyVendor mkDefault fix —
    # its prepared-source (deps) packages default proxyVendor = true and
    # emit "go-standard.proxyVendor = true is ignored when deps are set"
    # on every evo-x2 eval. Follow our root pin (64f2927b) which defaults
    # proxyVendor off for deps consumers.
    crm.inputs.go-nix-helpers.follows = "go-nix-helpers";
    crush-config.inputs.flake-parts.follows = "flake-parts";
    crush-config.inputs.nixpkgs.follows = "nixpkgs";
    crush-daily.inputs.flake-parts.follows = "flake-parts";
    crush-daily.inputs.go-nix-helpers.follows = "go-nix-helpers";
    crush-daily.inputs.nixpkgs.follows = "nixpkgs";
    # DMS floats on master (owner: "always on latest", 2026-10-25). It rode
    # the (now-removed) nixpkgs-unstable follow from 2026-10-25 to
    # 2026-11-06 (tip go.mod floor go >= 1.27.3 vs the root pin's 1.27.2);
    # collapsed back to the root follow when the root itself floated to
    # nixos-unstable (2026-11-06).
    dankMaterialShell.inputs.nixpkgs.follows = "nixpkgs";
    discordsync.inputs.flake-parts.follows = "flake-parts";
    discordsync.inputs.treefmt-nix.follows = "treefmt-nix";
    disko.inputs.nixpkgs.follows = "nixpkgs";
    dnsblockd.inputs.flake-parts.follows = "flake-parts";
    dnsblockd.inputs.go-nix-helpers.follows = "go-nix-helpers";
    dnsblockd.inputs.nixpkgs.follows = "nixpkgs";
    docs-gates.inputs.nixpkgs.follows = "nixpkgs";
    docs-gates.inputs.git-hooks.follows = "git-hooks";
    # treefmt-nix arrives DEEP under docs-gates' own erraudit copy: upstream
    # gained the erraudit input in the 2026-11-04 lock refresh (erraudit_3 =
    # same rev as our root pin 3d1f7ed3), and erraudit's go-nix-helpers pin
    # locks its own treefmt copy (27b3b12a vs root 0d6d739a) — eval-only
    # dep, journal/papdashboard deep-override precedent.
    # crm carries its OWN docs-gates copy (aa6681aa -> erraudit 3d1f7ed3 ->
    # go-nix-helpers): input overrides are per-graph-path, so the root
    # docs-gates override above never reaches crm's subtree and the same
    # deep treefmt copy regrew there (audit failure 2026-11-06).
    emeet-pixyd.inputs.nixpkgs.follows = "nixpkgs";
    emeet-pixyd.inputs.home-manager.follows = "home-manager";
    erraudit.inputs.go-nix-helpers.follows = "go-nix-helpers";
    erraudit.inputs.nixpkgs.follows = "nixpkgs";
    file-and-image-renamer.inputs.flake-parts.follows = "flake-parts";
    # Without this, the input locks its own go-nix-helpers via git+ssh:
    # (git insteadOf pollution) — divergent narHash vs the top-level
    # github: fetch, the "NAR hash mismatch" daemon-cache trap (docs/agents/nix-flakes.md).
    # cvagent: flake-parts + treefmt-nix are eval-only for the consumed
    # package (packages.default is a buildGoModule — neither is in the
    # closure), so the infra follows are safe; its nixpkgs stays on
    # upstream's own pins (FOD validated there, deliberate list in
    # lib/lock-audit.nix).
    cvagent.inputs.flake-parts.follows = "flake-parts";
    cvagent.inputs.treefmt-nix.follows = "treefmt-nix";
    # Nested: cvagent's go-nix-helpers dep locks its own treefmt-nix deep
    # copy (follow-audit hit, 2026-11-04 lock move to 2b735e5) — eval-only,
    # safe to follow the root pin like the parent lines above.
    cvagent.inputs.go-nix-helpers.inputs.treefmt-nix.follows = "treefmt-nix";
    # Deeper hop of the same class (follow-audit hit, 2026-11-06 lock move to
    # b9f0acf): cvagent's go-humanize-linter dep locks go-nix-helpers, whose
    # treefmt-nix deep copy regrows — eval-only, follow the root pin.
    cvagent.inputs.go-humanize-linter.inputs.go-nix-helpers.inputs.treefmt-nix.follows = "treefmt-nix";
    # timesheets + invoices (2026-11-10 deployment): flake-parts + treefmt-nix
    # (+ git-hooks, invoices only) are eval-only for the consumed packages
    # (both packages.default are buildGoModule — none in the closure), so the
    # infra follows are safe; their nixpkgs stay on upstream's own pins
    # (vendorHashes probe-verified at the locked revs, deliberate list in
    # lib/lock-audit.nix).
    timesheets.inputs.flake-parts.follows = "flake-parts";
    timesheets.inputs.treefmt-nix.follows = "treefmt-nix";
    invoices.inputs.flake-parts.follows = "flake-parts";
    invoices.inputs.treefmt-nix.follows = "treefmt-nix";
    invoices.inputs.git-hooks.follows = "git-hooks";
    knowledge-graph.inputs.flake-parts.follows = "flake-parts";
    knowledge-graph.inputs.treefmt-nix.follows = "treefmt-nix";
    file-and-image-renamer.inputs.go-nix-helpers.follows = "go-nix-helpers";
    file-and-image-renamer.inputs.nixpkgs.follows = "nixpkgs";
    flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";
    flake-utils.inputs.systems.follows = "systems";
    go-auto-upgrade.inputs.go-nix-helpers.follows = "go-nix-helpers";
    go-auto-upgrade.inputs.nixpkgs.follows = "nixpkgs";
    go-cqrs-lite.inputs.flake-parts.follows = "flake-parts";
    go-cqrs-lite.inputs.go-nix-helpers.follows = "go-nix-helpers";
    go-cqrs-lite.inputs.nixpkgs.follows = "nixpkgs";
    go-cqrs-lite.inputs.treefmt-nix.follows = "treefmt-nix";
    brandid-lint.inputs.flake-parts.follows = "flake-parts";
    brandid-lint.inputs.nixpkgs.follows = "nixpkgs";
    brandid-lint.inputs.treefmt-nix.follows = "treefmt-nix";
    google-cloud-inventory.inputs.nixpkgs.follows = "nixpkgs";
    go-health-dashboard.inputs.flake-parts.follows = "flake-parts";
    go-health-dashboard.inputs.nixpkgs.follows = "nixpkgs";
    go-health-dashboard.inputs.treefmt-nix.follows = "treefmt-nix";
    go-humanize-linter.inputs.flake-parts.follows = "flake-parts";
    go-humanize-linter.inputs.go-nix-helpers.follows = "go-nix-helpers";
    go-humanize-linter.inputs.nixpkgs.follows = "nixpkgs";
    go-structure-linter.inputs.go-nix-helpers.follows = "go-nix-helpers";
    go-structure-linter.inputs.nixpkgs.follows = "nixpkgs";
    go-taskqueue.inputs.nixpkgs.follows = "nixpkgs";
    golangci-lint-auto-configure.inputs.go-nix-helpers.follows = "go-nix-helpers";
    golangci-lint-auto-configure.inputs.nixpkgs.follows = "nixpkgs";
    helium.inputs.nixpkgs.follows = "nixpkgs";
    helium.inputs.utils.follows = "flake-utils";
    herdr.inputs.nixpkgs.follows = "nixpkgs";
    # herdr resolves rust-overlay from the lock graph (node rust-overlay,
    # 4cdea398) whose lib/mk-aggregated.nix still uses the deprecated
    # stdenv.isLinux/isDarwin accessors — eval warnings on every evo-x2
    # eval that renders the herdr Rust toolchain. Follow our explicit root
    # pin (master, migrated to stdenv.hostPlatform.*).
    herdr.inputs.rust-overlay.follows = "rust-overlay";
    hermes-agent.inputs.flake-parts.follows = "flake-parts";
    # 2026-11-12: the root's patchelf matters ONLY via this follows edge
    # (hermes's patchelfFixed pairs against it); rerouted to nixpkgs-hermes
    # above, so the root serves the rest of the fleet on the f4a03c00 pin
    # below (proof2-proven for every floated tool; tip's newer stdenv broke
    # cvagent/journal/discordsync/pma in proof4). PIN LIFTED 2026-11-20:
    # the root floats again (0bb82723, proof3 green); hermes still rides
    # nixpkgs-hermes below.
    hermes-agent.inputs.nixpkgs.follows = "nixpkgs-hermes";
    # Upstream pins its own uv2nix (2026-07-28) whose lib/build.nix still
    # uses the deprecated stdenv.isDarwin/isLinux accessors — eval warnings
    # on every hermes eval. Follow our root pin (a24323e9, migrated to
    # stdenv.hostPlatform.*) instead.
    hermes-agent.inputs.uv2nix.follows = "uv2nix";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
    inboxclean.inputs.nixpkgs.follows = "nixpkgs";
    # inboxclean.inputs.templ.follows REMOVED 2026-10-25: forcing the root
    # templ CLI into inboxclean breaks it whenever the CLI outruns the
    # go.mod runtime (undefined templruntime.NewAttributeExpression).
    # InboxClean pins its own templ v0.3.1070 tag, matching its go.mod.
    index.inputs.nixpkgs.follows = "nixpkgs";
    library-policy.inputs.flake-parts.follows = "flake-parts";
    library-policy.inputs.go-nix-helpers.follows = "go-nix-helpers";
    library-policy.inputs.nixpkgs.follows = "nixpkgs";
    md-go-validator.inputs.flake-parts.follows = "flake-parts";
    md-go-validator.inputs.nixpkgs.follows = "nixpkgs";
    md-go-validator.inputs.treefmt-nix.follows = "treefmt-nix";
    domains.inputs.flake-parts.follows = "flake-parts";
    domains.inputs.git-hooks.follows = "git-hooks";
    domains.inputs.nixpkgs.follows = "nixpkgs";
    domains.inputs.treefmt-nix.follows = "treefmt-nix";
    # 2026-11-12: retargeted to nixpkgs-hermes (llama-rag follower-skew
    # pattern). The durable f4a03c00 root pin broke vanilla trunk's
    # zstd-sys pkg-config probe (pin LIFTED 2026-11-20: root floats at
    # 0bb82723), and monitor365's flake imports the
    # followed nixpkgs WITHOUT our overlays (the hermes legacyPackages
    # class — consumer overlays cannot reach it), so the taskchampion
    # overlay is unreachable from here. f9a75f41 is the proven monitor365
    # graph: green as root until the pin move, and the first failing
    # proof (2026-11-12 16:33 nh deploy) carried zero monitor365
    # failures. LIFT: root's trunk packaging probes clean bare on the
    # pinned rev — collapse back to "nixpkgs".
    monitor365.inputs.nixpkgs.follows = "nixpkgs-hermes";
    mr-sync.inputs.flake-parts.follows = "flake-parts";
    mr-sync.inputs.go-nix-helpers.follows = "go-nix-helpers";
    mr-sync.inputs.nixpkgs.follows = "nixpkgs";
    modloc.inputs.flake-parts.follows = "flake-parts";
    modloc.inputs.go-nix-helpers.follows = "go-nix-helpers";
    modloc.inputs.nixpkgs.follows = "nixpkgs";
    niri.inputs.nixpkgs.follows = "nixpkgs";
    niri-session-manager.inputs.nixpkgs.follows = "nixpkgs";
    niri-session-manager.inputs.treefmt-nix.follows = "treefmt-nix";
    nix-amd-npu.inputs.flake-parts.follows = "flake-parts";
    nix-amd-npu.inputs.nixpkgs.follows = "nixpkgs";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";
    nix-email.inputs.flake-parts.follows = "flake-parts";
    nix-email.inputs.nixpkgs.follows = "nixpkgs";
    nix-ssh-config.inputs.flake-parts.follows = "flake-parts";
    nix-ssh-config.inputs.home-manager.follows = "home-manager";
    nix-ssh-config.inputs.nixpkgs.follows = "nixpkgs";
    nix-ssh-config.inputs.treefmt-nix.follows = "treefmt-nix";
    nix-base.inputs.flake-parts.follows = "flake-parts";
    nix-base.inputs.home-manager.follows = "home-manager";
    nix-base.inputs.nixpkgs.follows = "nixpkgs";
    nix-base.inputs.treefmt-nix.follows = "treefmt-nix";
    nix-base.inputs.helium.follows = "helium";
    nix-base.inputs.nix-darwin.follows = "nix-darwin";
    nixos-hardware.inputs.nixpkgs.follows = "nixpkgs";
    nixos-modules.inputs.nixpkgs.follows = "nixpkgs";
    nixos-modules.inputs.treefmt-nix.follows = "treefmt-nix";
    # docs-gates (added 2026-11-13) is eval-only for the collection; its
    # own nixpkgs pin floats unstable — follow ours (the 177d0540 deep
    # copy the lock-audit gate rejected).
    # erraudit's go-nix-helpers locks its own treefmt-nix deep copy —
    # eval-only formatter dep, always safe to follow ours.
    nur.inputs.flake-parts.follows = "flake-parts";
    nur.inputs.nixpkgs.follows = "nixpkgs";
    otel-tui.inputs.flake-utils.follows = "flake-utils";
    otel-tui.inputs.nixpkgs.follows = "nixpkgs";
    overview.inputs.flake-parts.follows = "flake-parts";
    overview.inputs.go-nix-helpers.follows = "go-nix-helpers";
    overview.inputs.nixpkgs.follows = "nixpkgs";
    # overview.inputs.templ-cli.follows REMOVED 2026-10-25: overview pins
    # templ-cli v0.3.1070 to match its go.mod runtime. A newer generator
    # here emits templruntime.NewAttributeExpression, which that runtime
    # does not have — this follows line WAS the 2026-10-23 build break.
    pim-sync.inputs.flake-parts.follows = "flake-parts";
    pim-sync.inputs.go-nix-helpers.follows = "go-nix-helpers";
    pim-sync.inputs.nixpkgs.follows = "nixpkgs";
    project-dependency-graph.inputs.flake-parts.follows = "flake-parts";
    project-discovery-daemon.inputs.flake-parts.follows = "flake-parts";
    project-discovery-daemon.inputs.go-nix-helpers.follows = "go-nix-helpers";
    project-discovery-daemon.inputs.nixpkgs.follows = "nixpkgs";
    # treefmt-nix also arrives NESTED three levels down via pdd's own lock:
    # docs-gates -> erraudit -> go-nix-helpers (a copy at a different rev than
    # root's treefmt-nix; eval-only dep, always safe to follow — the
    # journal/bank-sync shape).
    project-meta.inputs.flake-parts.follows = "flake-parts";
    project-meta.inputs.go-nix-helpers.follows = "go-nix-helpers";
    project-meta.inputs.nixpkgs.follows = "nixpkgs";
    projects-management-automation.inputs.flake-parts.follows = "flake-parts";
    pyproject-build-systems.inputs.nixpkgs.follows = "nixpkgs";
    pyproject-build-systems.inputs.pyproject-nix.follows = "pyproject-nix";
    pyproject-build-systems.inputs.uv2nix.follows = "uv2nix";
    pyproject-nix.inputs.nixpkgs.follows = "nixpkgs";
    rust-overlay.inputs.nixpkgs.follows = "nixpkgs";
    samber-linter.inputs.go-nix-helpers.follows = "go-nix-helpers";
    samber-linter.inputs.nixpkgs.follows = "nixpkgs";
    silent-sddm.inputs.nixpkgs.follows = "nixpkgs";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";
    storage-collector.inputs.nixpkgs.follows = "nixpkgs";
    superfile.inputs.flake-utils.follows = "flake-utils";
    superfile.inputs.nixpkgs.follows = "nixpkgs";
    todo-list-ai.inputs.nixpkgs.follows = "nixpkgs";
    tracking-papers.inputs.flake-parts.follows = "flake-parts";
    tracking-papers.inputs.nixpkgs.follows = "nixpkgs";
    treefmt-full-flake.inputs.flake-parts.follows = "flake-parts";
    treefmt-full-flake.inputs.nixpkgs.follows = "nixpkgs";
    treefmt-full-flake.inputs.treefmt-nix.follows = "treefmt-nix";
    treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";
    uv2nix.inputs.nixpkgs.follows = "nixpkgs";
    uv2nix.inputs.pyproject-nix.follows = "pyproject-nix";
    vision-review-agent.inputs.flake-parts.follows = "flake-parts";
    vision-review-agent.inputs.nixpkgs.follows = "nixpkgs";
    vision-review-agent.inputs.treefmt-nix.follows = "treefmt-nix";
    # 2026-10-14 deep treefmt-nix collapse (9 lock copies → 1): these deep
    # edges — a tool's copy of ANOTHER tool locking treefmt-nix — had been
    # classed "not fixable from SystemNix", but Nix input overrides chain
    # to any depth, so the root pins a nested flake's copy directly. All
    # copies are eval-only deps (never enter FOD hashes): 7 moved older
    # revs onto root's 0d6d739 (6× 27b3b12, 1× ae79109), 1
    # (nsfw-classifier → go-cqrs-lite) was already at root's rev — pure
    # alias. Regrowth is guarded by the deep-treefmt leg in
    # lib/lock-audit.nix; the other deep infra classes stay upstream-queued.
    discordsync.inputs.art-dupl.inputs.treefmt-nix.follows = "treefmt-nix";
    inboxclean.inputs.art-dupl.inputs.treefmt-nix.follows = "treefmt-nix";
    library-policy.inputs.art-dupl.inputs.treefmt-nix.follows = "treefmt-nix";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.treefmt-nix.follows = "treefmt-nix";
    pim-sync.inputs.go-nix-helpers.inputs.treefmt-nix.follows = "treefmt-nix";
    # hardware-identity is consumed for one package (the `hwid` CLI on every
    # host's PATH), a Rust build with no hash to shim: built from the root
    # nixpkgs, so its nixpkgs follows root.
    hardware-identity.inputs.nixpkgs.follows = "nixpkgs";
    # pink-ribbon is module-only consumption for this flake (a user unit plus
    # two packages, all built from the root nixpkgs): its nixpkgs follows root.
    pink-ribbon.inputs.nixpkgs.follows = "nixpkgs";

    # ─── identity follows (2026-12-17 lock dedup) ───────────────────────
    # Nix locks one node per input-graph PATH, so one source at one rev is
    # stored once (same narHash, same store path) and LISTED once per path
    # that resolves to it: the 2026-12-17 census found 647 nodes for 353
    # distinct contents. The lines below collapse every twin that no
    # upstream decision holds apart — 647 → 461 nodes, 353 → 344 distinct
    # contents, and no derivation moved (every root input's
    # packages.x86_64-linux, the root packages and devShells, and all six
    # host closures were compared before and after). Most lines are pure
    # identity merges (both sides one store path). Five are forward moves
    # to a root input for a dep its consumer declares FLOATING (docs-gates'
    # and nixos-modules' lint tools, the helper under tracking-papers, one
    # flake-parts): measured with the same comparison, zero derivation
    # change; the old revs on those five paths left the lock (nine).
    # HELD twins are not listed here, and lib/lock-audit.nix excuses them:
    #  - an upstream pin: the consumer's own flake.nix declares the input
    #    at a rev or a tag. `follows` is unconditional: it would override
    #    that pin and hold the consumer at the twin's rev after its next
    #    pin bump (silent for a Go `replace`). One store path each.
    #  - a `deliberate` row in lib/lock-audit.nix (FODs validated against
    #    the consumer's own pins; hermes-agent's graph).
    #  - two root names over one source (go-branded-id / brandid-lint,
    #    art-dupl / art-dupl-src): a root input is never re-pointed, and
    #    nix refuses a url block and a follows attribute on one root input.
    # A STALE FLOAT (a consumer's copy of a floating source at an older rev
    # than root's) is not a twin: moving it re-tools that consumer's build
    # (nsfw-classifier's go-cqrs-lite was measured: two derivations moved),
    # so it is left for a lock wave. 42 such revs remained on 2026-12-17 —
    # list them with the jq line in docs/agents/nix-flakes.md, "Identity
    # duplicates".
    # Shape: consumer.inputs.<dep>.follows = "<canonical input path>"; the
    # canonical is a root input, else a pinned twin, else the member with
    # inputs, else the shortest path. The audit prints the paste-ready line
    # for a new twin. A nested line whose consumer path became a follow is
    # dead and removed in the same change (nix only warns). A consumer that
    # stops building after a lock wave is fixed by floating its canonical
    # (`nix flake update <root input of the canonical path>`), never by
    # deleting the line. Procedure: docs/agents/nix-flakes.md, "Identity
    # duplicates".
    monitor365.inputs.rust-overlay.follows = "rust-overlay";
    crm.inputs.docs-gates.inputs.erraudit.inputs.flake-parts.follows =
      "audiblesync/go-nix-helpers/flake-parts";
    inboxclean.inputs.art-dupl.inputs.flake-parts.follows = "audiblesync/go-nix-helpers/flake-parts";
    library-policy.inputs.art-dupl.inputs.flake-parts.follows =
      "audiblesync/go-nix-helpers/flake-parts";
    nsfw-classifier.inputs.art-dupl.inputs.flake-parts.follows =
      "audiblesync/go-nix-helpers/flake-parts";
    buildflow.inputs.go-branded-id.follows = "branching-flow/go-branded-id";
    crush-daily.inputs.go-branded-id.follows = "branching-flow/go-branded-id";
    go-cqrs-lite.inputs.go-branded-id.follows = "branching-flow/go-branded-id";
    library-policy.inputs.go-branded-id.follows = "branching-flow/go-branded-id";
    mr-sync.inputs.go-branded-id.follows = "branching-flow/go-branded-id";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.go-branded-id.follows = "branching-flow/go-branded-id";
    overview.inputs.go-branded-id.follows = "branching-flow/go-branded-id";
    project-meta.inputs.go-branded-id.follows = "branching-flow/go-branded-id";
    projects-management-automation.inputs.go-branded-id.follows = "branching-flow/go-branded-id";
    crush-daily.inputs.go-error-family.follows = "branching-flow/go-error-family";
    go-cqrs-lite.inputs.go-error-family.follows = "branching-flow/go-error-family";
    go-humanize-linter.inputs.go-error-family.follows = "branching-flow/go-error-family";
    library-policy.inputs.go-error-family.follows = "branching-flow/go-error-family";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.go-error-family.follows =
      "branching-flow/go-error-family";
    project-meta.inputs.go-error-family.follows = "branching-flow/go-error-family";
    projects-management-automation.inputs.go-error-family.follows = "branching-flow/go-error-family";
    go-cqrs-lite.inputs.go-output.follows = "branching-flow/go-output";
    library-policy.inputs.go-output.follows = "branching-flow/go-output";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.go-output.follows = "branching-flow/go-output";
    projects-management-automation.inputs.go-output.follows = "branching-flow/go-output";
    buildflow.inputs.gogenfilter.follows = "branching-flow/gogenfilter";
    erraudit.inputs.gogenfilter.follows = "branching-flow/gogenfilter";
    go-cqrs-lite.inputs.gogenfilter.follows = "branching-flow/gogenfilter";
    go-humanize-linter.inputs.gogenfilter.follows = "branching-flow/gogenfilter";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.gogenfilter.follows = "branching-flow/gogenfilter";
    project-meta.inputs.gogenfilter.follows = "branching-flow/gogenfilter";
    projects-management-automation.inputs.gogenfilter.follows = "branching-flow/gogenfilter";
    library-policy.inputs.go-dag-app.follows = "buildflow/go-dag-app";
    go-humanize-linter.inputs.go-linter-sdk.follows = "buildflow/go-linter-sdk";
    go-cqrs-lite.inputs.go-ndjson.follows = "buildflow/go-ndjson";
    library-policy.inputs.go-ndjson.follows = "buildflow/go-ndjson";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.go-ndjson.follows = "buildflow/go-ndjson";
    projects-management-automation.inputs.go-ndjson.follows = "buildflow/go-ndjson";
    mr-sync.inputs.project-discovery-sdk.follows = "buildflow/project-discovery-sdk";
    project-meta.inputs.project-discovery-sdk.follows = "buildflow/project-discovery-sdk";
    projects-management-automation.inputs.project-meta.follows = "buildflow/project-meta";
    go-cqrs-lite.inputs.samber-do-auditlog.follows = "buildflow/samber-do-auditlog";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.samber-do-auditlog.follows =
      "buildflow/samber-do-auditlog";
    projects-management-automation.inputs.samber-do-auditlog.follows = "buildflow/samber-do-auditlog";
    project-discovery-daemon.inputs.docs-gates.inputs.git-hooks.follows = "crm/docs-gates/git-hooks";
    crush-daily.inputs.go-cqrs-lite.follows = "crm/go-cqrs-lite";
    discordsync.inputs.templ-cli.inputs.nixpkgs.follows = "crm/nixpkgs-dprint";
    go-cqrs-lite.inputs.templ.inputs.nixpkgs.follows = "crm/nixpkgs-dprint";
    inboxclean.inputs.templ.inputs.nixpkgs.follows = "crm/nixpkgs-dprint";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.templ.inputs.nixpkgs.follows = "crm/nixpkgs-dprint";
    templ.inputs.gitignore.inputs.nixpkgs.follows = "crm/nixpkgs-dprint";
    templ.inputs.version.inputs.nixpkgs.follows = "crm/nixpkgs-dprint";
    library-policy.inputs.go-etag.follows = "crush-daily/go-etag";
    overview.inputs.go-etag.follows = "crush-daily/go-etag";
    projects-management-automation.inputs.go-retry.follows = "crush-daily/go-retry";
    library-policy.inputs.httputil.follows = "crush-daily/httputil";
    crm.inputs.docs-gates.inputs.erraudit.inputs.go-nix-helpers.follows =
      "cvagent/go-humanize-linter/go-nix-helpers";
    cvagent.inputs.go-humanize-linter.inputs.go-nix-helpers.inputs.flake-parts.follows =
      "discordsync/art-dupl/flake-parts";
    invoices.inputs.go-nix-helpers.inputs.flake-parts.follows = "discordsync/art-dupl/flake-parts";
    crush-daily.inputs.go-flightrecorder.follows = "discordsync/go-flightrecorder";
    crm.inputs.docs-gates.inputs.erraudit.inputs.gogenfilter.follows = "discordsync/gogenfilter";
    storbi.inputs.templ.inputs.nixpkgs.follows = "discordsync/nixpkgs";
    buildflow.inputs.docs-gates.follows = "docs-gates";
    overview.inputs.go-filewatcher.follows = "erraudit/go-filewatcher";
    project-meta.inputs.go-filewatcher.follows = "erraudit/go-filewatcher";
    projects-management-automation.inputs.go-filewatcher.follows = "erraudit/go-filewatcher";
    crm.inputs.docs-gates.inputs.erraudit.inputs.go-filewatcher.follows =
      "file-and-image-renamer/go-filewatcher-src";
    crm.inputs.docs-gates.inputs.git-hooks.inputs.flake-compat.follows = "flake-compat";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.flake-parts.follows = "flake-parts";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.cmdguard.follows = "go-cqrs-lite/cmdguard";
    projects-management-automation.inputs.cmdguard.follows = "go-cqrs-lite/cmdguard";
    library-policy.inputs.go-atomic-write.follows = "go-cqrs-lite/go-atomic-write";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.go-atomic-write.follows = "go-cqrs-lite/go-atomic-write";
    project-meta.inputs.go-atomic-write.follows = "go-cqrs-lite/go-atomic-write";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.go-compliance.follows = "go-cqrs-lite/go-compliance";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.md-go-validator.follows = "go-cqrs-lite/md-go-validator";
    branching-flow.inputs.go-finding.follows = "go-finding";
    buildflow.inputs.go-finding.follows = "go-finding";
    go-cqrs-lite.inputs.go-finding.follows = "go-finding";
    go-humanize-linter.inputs.go-finding.follows = "go-finding";
    library-policy.inputs.go-finding.follows = "go-finding";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.go-finding.follows = "go-finding";
    projects-management-automation.inputs.go-finding.follows = "go-finding";
    cv.inputs.go-nix-helpers.follows = "go-nix-helpers";
    discordsync.inputs.go-nix-helpers.follows = "go-nix-helpers";
    go-taskqueue.inputs.go-nix-helpers.follows = "go-nix-helpers";
    index.inputs.go-nix-helpers.follows = "go-nix-helpers";
    io-surface.inputs.go-nix-helpers.follows = "go-nix-helpers";
    journal.inputs.go-nix-helpers.follows = "go-nix-helpers";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.go-nix-helpers.follows = "go-nix-helpers";
    nsfw-classifier.inputs.go-nix-helpers.follows = "go-nix-helpers";
    papdashboard.inputs.go-nix-helpers.follows = "go-nix-helpers";
    project-dependency-graph.inputs.go-nix-helpers.follows = "go-nix-helpers";
    projects-management-automation.inputs.go-nix-helpers.follows = "go-nix-helpers";
    storbi.inputs.go-nix-helpers.follows = "go-nix-helpers";
    browser-history.inputs.hardware-identity.inputs.nixpkgs.follows = "knowledge-graph/nixpkgs";
    project-discovery-daemon.inputs.docs-gates.inputs.nixpkgs.follows =
      "library-policy/art-dupl/nixpkgs";
    projects-management-automation.inputs.go-sse.follows = "library-policy/go-sse";
    storage-collector.inputs.crane.follows = "monitor365/crane";
    crm.inputs.docs-gates.inputs.erraudit.inputs.nixpkgs.follows = "nixpkgs";
    crm.inputs.docs-gates.inputs.git-hooks.inputs.nixpkgs.follows = "nixpkgs";
    crm.inputs.docs-gates.inputs.nixpkgs.follows = "nixpkgs";
    audiblesync.inputs.go-nix-helpers.inputs.nix2container.follows = "nsfw-classifier/nix2container";
    bank-sync.inputs.nix2container.follows = "nsfw-classifier/nix2container";
    go-nix-helpers.inputs.nix2container.follows = "nsfw-classifier/nix2container";
    projects-management-automation.inputs.go-composable-business-types.follows = "project-meta/go-composable-business-types";
    discordsync.inputs.templ-cli.inputs.gitignore.follows = "templ/gitignore";
    go-cqrs-lite.inputs.templ.inputs.gitignore.follows = "templ/gitignore";
    inboxclean.inputs.templ.inputs.gitignore.follows = "templ/gitignore";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.templ.inputs.gitignore.follows = "templ/gitignore";
    storbi.inputs.templ.inputs.gitignore.follows = "templ/gitignore";
    discordsync.inputs.templ-cli.inputs.version.follows = "templ/version";
    go-cqrs-lite.inputs.templ.inputs.version.follows = "templ/version";
    inboxclean.inputs.templ.inputs.version.follows = "templ/version";
    nsfw-classifier.inputs.go-cqrs-lite.inputs.templ.inputs.version.follows = "templ/version";
    storbi.inputs.templ.inputs.version.follows = "templ/version";
    nixos-modules.inputs.docs-gates.follows = "docs-gates";
    docs-gates.inputs.erraudit.follows = "erraudit";
    project-discovery-daemon.inputs.docs-gates.inputs.erraudit.follows = "erraudit";
    audiblesync.inputs.go-nix-helpers.inputs.flake-parts.follows = "flake-parts";
    tracking-papers.inputs.go-nix-helpers.follows = "go-nix-helpers";
    paperless-facts.inputs.flake-parts.follows = "flake-parts";
    paperless-facts.inputs.go-nix-helpers.follows = "go-nix-helpers";
    paperless-facts.inputs.go-nix-helpers.inputs.treefmt-nix.follows = "treefmt-nix";
    paperless-facts.inputs.go-nix-helpers.inputs.nix2container.follows =
      "nsfw-classifier/nix2container";
    paperless-facts.inputs.nixpkgs.follows = "knowledge-graph/nixpkgs";
    # The 2026-12-22 08:20 wave (pink-ribbon f2cc3eba to 8186d54a, crush-config
    # 1de05f51 to b22e6d29) brought nine twins back; the audit named each
    # line below the same hour (every eval of the tree threw until then).
    pink-ribbon.inputs.docs-gates.follows = "docs-gates";
    pink-ribbon.inputs.docs-gates.inputs.erraudit.inputs.flake-parts.follows = "flake-parts";
    pink-ribbon.inputs.docs-gates.inputs.erraudit.inputs.go-filewatcher.follows =
      "erraudit/go-filewatcher";
    pink-ribbon.inputs.docs-gates.inputs.erraudit.inputs.go-nix-helpers.follows = "go-nix-helpers";
    pink-ribbon.inputs.docs-gates.inputs.erraudit.inputs.go-nix-helpers.inputs.nix2container.follows =
      "nsfw-classifier/nix2container";
    pink-ribbon.inputs.docs-gates.inputs.erraudit.inputs.gogenfilter.follows =
      "branching-flow/gogenfilter";
    pink-ribbon.inputs.docs-gates.inputs.git-hooks.follows = "git-hooks";
    pink-ribbon.inputs.docs-gates.inputs.git-hooks.inputs.flake-compat.follows = "flake-compat";
    buildflow.inputs.erraudit.follows = "erraudit";
    # The three inputs of 2026-12-24 (touchbase, pingen-spike,
    # business-networking): the lines the audit printed at their locking.
    # touchbase and business-networking lock the root nixpkgs rev, so those
    # are identity merges. pingen-spike's own lock is older (0e38b80e), so
    # its nixpkgs follows the twin that holds that content (discordsync's,
    # a deliberate row): the package keeps the nixpkgs it was built with.
    # Nested lines under go-nix-helpers and docs-gates are not written: a
    # follow removes the nested inputs it would have overridden.
    business-networking.inputs.nixpkgs.follows = "nixpkgs";
    business-networking.inputs.go-nix-helpers.follows = "go-nix-helpers";
    pingen-spike.inputs.nixpkgs.follows = "discordsync/nixpkgs";
    touchbase.inputs.flake-parts.follows = "flake-parts";
    touchbase.inputs.nixpkgs.follows = "nixpkgs";
    touchbase.inputs.go-nix-helpers.follows = "go-nix-helpers";
    touchbase.inputs.docs-gates.follows = "docs-gates";
    # stargazer-log (2026-12-30): the three lines the audit printed at its
    # locking. Its own lock holds the root nixpkgs, go-nix-helpers and
    # flake-parts revs, so all three are identity merges (the nested
    # treefmt-nix and nix2container copies under go-nix-helpers go with the
    # follow).
    stargazer-log.inputs.nixpkgs.follows = "nixpkgs";
    stargazer-log.inputs.go-nix-helpers.follows = "go-nix-helpers";
    stargazer-log.inputs.flake-parts.follows = "flake-parts";

    # The four services of 2026-12-31 (GmbH, german-business-contract-
    # automation, legal-graph-ai-system, ksef-sandbox): the lines the audit
    # printed at their locking, twelve in all. Each one's own lock holds the
    # root nixpkgs, flake-parts and treefmt-nix revs (all four build on the
    # nixpkgs the running system is built from), so every line is an identity
    # merge: the packages are built by the nixpkgs they were made with.
    GmbH.inputs.nixpkgs.follows = "nixpkgs";
    GmbH.inputs.flake-parts.follows = "flake-parts";
    GmbH.inputs.treefmt-nix.follows = "treefmt-nix";
    german-business-contract-automation.inputs.nixpkgs.follows = "nixpkgs";
    german-business-contract-automation.inputs.flake-parts.follows = "flake-parts";
    german-business-contract-automation.inputs.treefmt-nix.follows = "treefmt-nix";
    legal-graph-ai-system.inputs.nixpkgs.follows = "nixpkgs";
    legal-graph-ai-system.inputs.flake-parts.follows = "flake-parts";
    legal-graph-ai-system.inputs.treefmt-nix.follows = "treefmt-nix";
    ksef-sandbox.inputs.nixpkgs.follows = "nixpkgs";
    ksef-sandbox.inputs.flake-parts.follows = "flake-parts";
    ksef-sandbox.inputs.treefmt-nix.follows = "treefmt-nix";
  };

  outputs =
    inputs@{
      flake-parts,
      nixpkgs,
      nix-ssh-config,
      crush-config,
      superfile,
      ...
    }:
    let
      inherit (nixpkgs) lib;
      overlays = import ./overlays inputs;
      inherit (overlays)
        sharedOverlays
        linuxOnlyOverlays
        disableTests
        pythonTest
        ;

      # Auto-discover NixOS modules from modules/nixos/{services,desktop}/.
      # Convention: filename (minus .nix) IS the module name and MUST be unique
      # across all scanned directories (it becomes flake.nixosModules.<name>).
      # Non-module files must start with _ (e.g., _signoz-alerts.nix).
      # Non-.nix files and directories are ignored automatically.
      moduleDirs = [
        ./modules/nixos/services
        ./modules/nixos/desktop
      ];
      discoveredModules = lib.concatMap (
        dir:
        let
          files = lib.filterAttrs (n: v: v == "regular" && lib.hasSuffix ".nix" n && !(lib.hasPrefix "_" n)) (
            builtins.readDir dir
          );
        in
        lib.mapAttrsToList (file: _: {
          path = dir + "/${file}";
          module = lib.removeSuffix ".nix" file;
        }) files
      ) moduleDirs;

      discoveredModulePaths = map (m: m.path) discoveredModules;

      # Shared Home Manager configuration — only user/home file path differs per system
      sharedHomeManagerConfig = {
        useGlobalPkgs = true;
        useUserPackages = true;
        backupFileExtension = "backup";
        overwriteBackup = true;
      };

      # Shared theme (Catppuccin Mocha palette)
      theme = import ./platforms/common/theme.nix;

      # Shared extraSpecialArgs for Home Manager — available in all platform home.nix files
      sharedHomeManagerSpecialArgs = {
        inherit nix-ssh-config crush-config superfile;
        inherit (theme) colorScheme;
      };

      # LarsArtmann Go tool packages — single source of truth in lib/lars-packages.nix.
      # Referenced by perSystem.packages (for nix build .#X) and passed to base.nix
      # via specialArgs (for environment.systemPackages).
      mkLarsPackages = import ./lib/lars-packages.nix { inherit lib inputs; };

      # Eval-time guard: the nix global registry rewrites github:NixOS/nixpkgs/nixos-unstable
      # to a tarball URL. The tarball pointer can be stale, silently downgrading nixpkgs
      # by months. This assertion fails nix flake check / nix eval if the regression recurs.
      # Uses builtins.seq to force eager evaluation (Nix is lazy — an unreferenced let
      # binding would never fire).
      lockFile = builtins.fromJSON (builtins.readFile ./flake.lock);
      nixpkgsLockType = lockFile.nodes.nixpkgs.original.type or "unknown";
      nixpkgsTarballGuard =
        assert
          nixpkgsLockType == "github"
          || throw ''
            nixpkgs flake.lock regression: original type is "${nixpkgsLockType}", expected "github".
            The nix global registry rewrote nixpkgs to a tarball which may be stale.
            Fix: manually edit flake.lock nodes.nixpkgs.original to type "github".
          '';
        true;

      # Eval-time guard: hardcoded version pins in flake input URLs. A hard
      # pin (rev/tag in the URL path, ?rev=, ?ref=<tag>) makes `nix flake
      # lock --update-input <input>` a SILENT NO-OP — bumps then require
      # flake.nix edits, and pins rot unnoticed (the 2026-10-14 class: four
      # rollback pins landed in one lock wave, each hiding a stale upstream
      # vendorHash behind an URL nobody remembers to lift). The former
      # inline ?rev= guard is consolidated here. Scans the DECLARED URLs
      # from the flake.nix SOURCE TEXT (primary truth — catches pins even
      # when flake.lock is stale; the outputs-level `inputs` binding is
      # resolved flakes — url-less, and iterating it recurses via self)
      # plus the lock's originals for ?rev=; git+file: interim pins are
      # exempt. Allowlist (documented rollback pins, traced on every eval;
      # stale entries fail) + semantics: lib/flake-input-pin-audit.nix.
      flakeInputPinAudit = import ./lib/flake-input-pin-audit.nix {
        flakeSource = builtins.readFile ./flake.nix;
        lock = lockFile;
      };
      flakeInputPinAuditGuard =
        assert
          flakeInputPinAudit.violations == [ ]
          || throw ''
            flake.nix carries hardcoded version pins in input URLs:
              ${lib.concatStringsSep "\n  " flakeInputPinAudit.violations}
            Do not edit flake.lock by hand to work around this.
            Pin policy: ?ref=master / ?ref=refs/heads/master (lock updates then track the branch), or — ONLY for a documented rollback/FOD-freeze reason — register the input in lib/flake-input-pin-audit.nix `allowlist` with the reason + LIFT condition.
            A rev-in-URL pin is only durable when the ROOT-referenced lock node carries the same rev; a split lock (an orphan node at a different rev) is a violation, not a warning.
          '';
        if flakeInputPinAudit.warnings == [ ] then
          true
        else
          builtins.trace (
            "flake-input-pin-audit: deliberate input pins in effect (LIFT these when their condition clears):\n    "
            + lib.concatStringsSep "\n    " flakeInputPinAudit.warnings
          ) true;
      # flake.lock hygiene gate (2026-10-02 dedup): fails eval when a root
      # input re-grows its own infra-dep lock node (blanket lock waves do
      # this silently), and since 2026-12-17 when two lock nodes carry one
      # `locked` content that no upstream pin, root twin or deliberate row
      # holds apart (the identity-follows group above). Semantics +
      # deliberate non-follows: lib/lock-audit.nix.
      lockAuditViolations = import ./lib/lock-audit.nix {
        lock = builtins.fromJSON (builtins.readFile ./flake.lock);
      };
      lockAuditGuard =
        assert
          lockAuditViolations == [ ]
          || throw ''
            flake.lock infra-follows audit failed:
              ${lib.concatStringsSep "\n  " lockAuditViolations}
            Fix: add '<input>.inputs.<dep>.follows = "<dep>";' to the infra-follows group at the end of the inputs attrset in flake.nix (eval-only deps are always safe to follow) — or, for a root-owned edge whose consumer's FODs were validated against its own pin, a documented entry in lib/lock-audit.nix `deliberate`. An identity twin's line names its canonical input PATH and belongs in the identity-follows group; never follow a dep a consumer declares at a rev or tag.
          '';
        true;
      allEvalGuards = builtins.seq nixpkgsTarballGuard (
        builtins.seq flakeInputPinAuditGuard lockAuditGuard
      );
    in
    builtins.seq allEvalGuards flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "aarch64-darwin"
        "x86_64-linux"
      ];

      # Import the split perSystem parts (formatter, packages, devShells,
      # checks, apps — flake/parts/) + the auto-discovered service modules —
      # registered as flake-parts modules (inputs.self.nixosModules.*).
      # Part files receive `inputs` via mkFlake specialArgs and the shared
      # bindings below via _module.args (see docs/agents/nix-flakes.md).
      imports = [
        ./flake/parts/pkgs.nix
        ./flake/parts/formatter.nix
        ./flake/parts/packages.nix
        ./flake/parts/devshells.nix
        ./flake/parts/apps.nix
        ./flake/parts/checks/lint-static.nix
        ./flake/parts/checks/integration-manifest.nix
        ./flake/parts/checks/registry-matrix.nix
        ./flake/parts/checks/fixtures-forgejo.nix
        ./flake/parts/checks/fixtures-storage.nix
        ./flake/parts/checks/fixtures-migrations.nix
        ./flake/parts/checks/fixtures-drive-ingest.nix
        ./flake/parts/checks/selftests.nix
        ./flake/parts/checks/doc-counts.nix
        ./flake/parts/checks/research-index.nix
        ./flake/parts/checks/features-drift.nix
        ./flake/parts/checks/dnsblockd-guards.nix
        ./flake/parts/checks/lib-parse-memory.nix
        ./flake/parts/checks/cv-relogin-guards.nix
        ./flake/parts/checks/ai-meter-guards.nix
        ./flake/parts/checks/paperless-facts-guards.nix
        ./flake/parts/checks/paperless-guards.nix
        ./flake/parts/checks/ciview-guards.nix
        ./flake/parts/checks/touchbase-guards.nix
        ./flake/parts/checks/bank-sync-guards.nix
        ./flake/parts/checks/browser-policy-guards.nix
        ./flake/parts/checks/dms-lock-pam-guards.nix
        ./flake/parts/checks/nix-import-lint.nix
        ./flake/parts/checks/systemnix-lint.nix
        ./flake/parts/checks/vm-tests.nix
      ]
      ++ discoveredModulePaths;

      # Values the part files need that are NOT raw flake inputs: computed
      # once here (they also feed systems/*.nix below) and injected as module
      # args. `root` is the flake source root — part files use it instead of
      # `./.`-relative paths (their own directory differs).
      _module.args = {
        inherit
          mkLarsPackages
          sharedOverlays
          linuxOnlyOverlays
          disableTests
          theme
          ;
        root = ./.;
      };

      # Executable disk-geometry specs (docs, not applied by any host —
      # see disko/samsung-tlc.nix for the discovery-trap rationale).
      flake.diskoConfigurations.samsung-tlc = import ./disko/samsung-tlc.nix;

      # System configurations — assembled in systems/*.nix (thin host files)
      flake = {
        # NOTE: lib/default.nix takes the lib as a SIMPLE parameter (`lib:`),
        # so it must be imported with the lib itself — `import ./lib lib`
        # (the let above binds it from the nixpkgs input). The historical
        # `import ./lib { inherit (nixpkgs) lib; }` form silently bound the
        # WRAPPER attrset `{ lib = … }` to the parameter (simple params take
        # the whole argument; only `{ lib }:` patterns select the field),
        # and every helper downstream failed with `attribute 'genAttrs'
        # missing`-class errors — the "flake.lib anomaly" root-caused
        # 2026-11-13.
        lib = import ./lib lib;

        darwinConfigurations."Lars-MacBook-Air" = import ./systems/darwin.nix {
          inherit
            inputs
            mkLarsPackages
            sharedOverlays
            sharedHomeManagerConfig
            sharedHomeManagerSpecialArgs
            ;
        };

        nixosConfigurations."evo-x2" = import ./systems/evo-x2.nix {
          inherit
            inputs
            mkLarsPackages
            sharedOverlays
            linuxOnlyOverlays
            pythonTest
            discoveredModules
            sharedHomeManagerConfig
            sharedHomeManagerSpecialArgs
            ;
        };

        nixosConfigurations."rpi3-dns" = import ./systems/rpi3-dns.nix {
          inherit
            inputs
            linuxOnlyOverlays
            sharedHomeManagerConfig
            sharedHomeManagerSpecialArgs
            ;
        };

        # kaby — the retired gaming PC (i7-7700K / 32 GB / GTX 1080) as a
        # home server. TWO outputs from ONE module: the installed system and
        # the bootable install image (`profile = "iso"`), so the medium and
        # the machine it installs cannot drift apart.
        nixosConfigurations."kaby" = import ./systems/kaby.nix { inherit inputs; };
        nixosConfigurations."kaby-iso" = import ./systems/kaby.nix {
          inherit inputs;
          profile = "iso";
        };

        # broadwell — the Dell Latitude E5450 laptop (i5-5300U / 8 GB) as a
        # small desk box: SSH, the labwc + Helium desktop, crush. One output.
        # The "vm" profile of the same module list is what
        # tests/test-broadwell-boot.nix boots.
        nixosConfigurations."broadwell" = import ./systems/broadwell.nix { inherit inputs; };
      };
    };
}
