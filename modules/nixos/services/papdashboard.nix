# Runbook: docs/services/papdashboard.md
# PapDashboard — event-sourced alert hub with NPU insight enricher
#
# Architecture (smart alerting, 2026-08):
#
#   Gatus ──(raw fast-path)──────────────────────────► Discord
#      │
#      └─(custom alerting provider, POST /api/ingest)► PapDashboard
#                                                        │ alert lifecycle (UI/SSE)
#                                                        ▼
#                                          insight enricher (this service)
#                                          correlates storm → collects evidence
#                                          (journalctl + HTTP metrics) → asks
#                                          FastFlowLM (NPU) for root cause →
#                                          publishes sourceApp="insight"
#                                                        │
#                                                        ▼
#                                          outbound Discord (FILTERED to
#                                          PAP_NOTIFY_SOURCE_APPS=insight)
#
# The raw Gatus→Discord path stays untouched (no single point of failure):
# if PapDashboard dies, raw alerts still flow. PapDashboard's outbound is
# filtered to insights only and targets its OWN webhook (sops
# papdashboard_insights_webhook_url), so raw alerts and LLM insights land
# in two separate Discord channels.
#
# DELEGATED 2026-11-08 (SUPERB phase-2 F3): the PAP_* environment contract
# and the unit skeleton (DynamicUser, state dir, journal-read supplementary
# group, start-limit window) live upstream —
# inputs.papdashboard.nixosModules.default. SystemNix layers ONLY site
# specifics: the vendorHash shim, the services.json tiles renderer +
# dashboard-icons pack gate, the sops env template + its secret check, the
# drift collector, the integration fan-out, and the fleet harden layer.
#
# Auth model (upstream re-pinned 2026-10-08, flake bump f12d5604 -> rev
# 81201c88; replaces the 2026-09-18 login-overlay model): the BROWSER surface
# (UI pages, /api/services, /api/system, fragments, SSE stream) is public AT
# THE APP by upstream contract (middleware/auth.go publicPaths, pinned by
# upstream auth_invariants tests) because SSE cannot carry headers, so an
# in-app key gate can never cover the stream. UI access control is the Caddy
# vHost: this service registers vHost.layer = "protected" (Pocket ID SSO for
# off-LAN; *.home.lan from the LAN is direct by design). The app-level
# PAP_API_KEY gate covers the MACHINE surface only (ingest, forwarder,
# dead-letter, batch/export); an empty key would disable it entirely, hence
# the mkSecretCheck ExecStartPre on the env template.
#
# FastFlowLM cold-loads 2-5 min on first insight request (socket activation
# on :52625 wakes the model; v1.0.2 weights are 21.6 GB) — hence the generous
# default LLM timeout (upstream 300s default is marginal at the boundary).
{
  inputs,
  ...
}:
{
  flake.nixosModules.papdashboard =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.papdashboard;
      inherit (config.networking) domain;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        mkSecretCheck
        ioTier
        ports
        ;

      # The vendorHash shim that rode this pin since the 2026-10-15 fleet
      # wave (re-measured ZNTUWEuj… on 2026-10-17 for the tile-logo bump)
      # is DROPPED 2026-10-17: upstream bakes the correct hash now
      # (PapDashboard vendorHash.nix = ZNTUWEuj…, commit d96ee6e), so the
      # override was a no-op re-stating upstream's own value. Re-add the
      # shim pattern only when a future lock bump hits a fresh FOD mismatch
      # upstream has not baked yet (class comment: lib/lars-packages.nix
      # flakePkgShim).
      # RE-ADDED 2026-10-23 (15:17 lock float): the new rev ships a go.sum
      # whose vendor output no longer matches its baked hash — first-hand
      # keep-going probe got sha256-mi1+rwiOkikTm7Xl9bfjDikP0y5/HwpqwZZHwI9ln+w
      # (specified g6Q8jl4X, got mi1+rwiO). Drop when upstream bakes it.
      # RE-STALE 2026-11-02 21:25 lock float: papdashboard@c0b29a36 spec
      # mi1+rwiO, got unmyEeVV (first-hand keep-going ×2,
      # ~/.cache/lockfloat/proof-rerun-20261102-2140.log + the interrupted
      # 21:03 run's cascade window). NOTE: a direct `nix build <go-modules
      # .drv>` probe false-greened rc=0 in the same window — it trusts an
      # already-registered CA realisation instead of re-verifying; only the
      # flake-attr toplevel proof is truth.
      # RE-STALE 2026-11-06 lock float: papdashboard@63425ee spec unmyEeVV,
      # got vEnbNwKK (float-proof-20261106-000533.log).
      # RE-STALE 2026-11-06 evening: papdashboard@ea0f5c4 spec WFAW8c, got
      # ktjyNhwo (first-hand, float-proof-20261106-230052.log — surfaced as
      # the sole root once the crm pin wave cleared the earlier layers).
      # RE-STALE 2026-11-07 float wave: papdashboard@382ba7c spec ktjyNhwo,
      # got L4OLuG1F (first-hand, float-proof-20261107-192958.log).
      # The vendorHash shim history (2026-10-23 → 2026-11-07 float waves,
      # each RE-STALE entry recording spec-vs-got hashes first-hand) is
      # superseded 2026-11-17: upstream bakes the correct hash again
      # (PapDashboard vendorHash.nix = DvH8r4DP… at c18dbb2, proven by the
      # 77bf82c hermetic build with an unchanged go.sum since), so the
      # override is dropped — the last shim value (L4OLuG1F for 382ba7c)
      # was stale the moment the metaengine relock moved go.sum. Re-add the
      # shim pattern only when a future lock bump hits a fresh FOD mismatch
      # upstream has not baked yet (class comment: lib/lars-packages.nix
      # flakePkgShim).
      # RE-ADDED 2026-11-28 (pre-deploy §11, ~/.cache/systemnix-fix/s11-run2.log
      # at tree 3f9d2145e): papdashboard@b45ce49d (upstream tip, lock == tip)
      # bakes spec KolwF06r but the FOD builds got fFrbr8eh under the current
      # root graph. Drop when upstream bakes fFrbr8eh or re-measures on a
      # graph-matching lock.
      papdashboardPkg =
        inputs.papdashboard.packages.${pkgs.stdenv.hostPlatform.system}.server.overrideAttrs
          {
            vendorHash = "sha256-zFLhsAJuKqo/sePmtvTlzEW595vw94ZUOCtnvTWiBmo=";
          };

      checkEnv = mkSecretCheck pkgs {
        name = "papdashboard-env";
        secretPath = config.sops.templates."papdashboard-env".path;
        message = "papdashboard: environment file is missing or empty (${
          config.sops.templates."papdashboard-env".path
        }) — API-key-gated ingest and outbound Discord will misbehave";
      };

      svcUrl = subdomain: "https://${subdomain}.${domain}";

      # Not a dashboard option: the SearXNG gate decides the default search
      # provider and the Search bookmark group (the SearXNG tile itself moved
      # to services.integration.searxng.homepage).
      searxEnabled = config.services.searx.enable or false;

      # Probe URLs for the PostgreSQL and Redis tiles: neither speaks HTTP,
      # so services.infra-health answers for them (200 = every target
      # healthy, 503 = at least one down). Without the bridge the tiles are
      # not probed and render without a dot.
      infraHealthUrl =
        path:
        if config.services.infra-health.enable or false then
          "http://127.0.0.1:${toString config.services.infra-health.port}${path}"
        else
          null;

      # Service icon pack for the dashboard tiles. Same upstream pack the
      # retired homepage-dashboard bundled (homarr-labs/dashboard-icons);
      # PapDashboard serves the copy below from PAP_ICONS_DIR at /icons/.
      # Rev/hash are pinned for the fixed-output source (hash prefetched with
      # `nix-prefetch-url --unpack`, 2026-10-17) — this is not a flake input,
      # so the flake-input pin audit does not apply.
      iconPackSrc = pkgs.fetchFromGitHub {
        owner = "homarr-labs";
        repo = "dashboard-icons";
        rev = "6d31345986eba2067a63eb41c1a5a87d4e8e850a";
        hash = "sha256-5Kf5QlzLpLQUVarqzmtRH7ZLqdPUM8VPvQG7viv/RPk=";
      };

      # Every tile the rendered config can emit (built-in groups + registry
      # fan-out), used for the icon gates below.
      allTiles = builtins.concatLists (map (g: g.tiles) cfg.dashboard.groups) ++ cfg.extraTiles;

      # A tile icon is legal as an absolute http(s) URL or as a pack file
      # name; anything else (mdi-*, si-*, a bare word) cannot resolve to a
      # file. PapDashboard rejects it at startup — the whole dashboard would
      # refuse to start on the next restart — so it fails the eval instead.
      iconIsValid =
        icon:
        icon == null
        || builtins.match "https?://.+" icon != null
        || builtins.match "[A-Za-z0-9][A-Za-z0-9._-]*\\.(png|svg|webp|jpg|jpeg|gif|avif)" icon != null;

      invalidIconTiles = builtins.filter (t: !(iconIsValid (t.icon or null))) allTiles;

      # PapDashboard refuses to start when a group carries two tiles with
      # the same name ("group \"X\" tile \"Y\": duplicate name" → exit 75 →
      # start-limit-hit, live 2026-10-25 14:30 when the tile-coverage work
      # added registry homepage tiles that duplicated legacy manual ones).
      # Computed over allGroups (post-fold) so registry-fanout collisions
      # with manual tiles fail at EVAL time, not at the next restart.
      duplicateTileNames = lib.unique (
        lib.concatLists (
          map (
            g:
            map (t: "${g.name}/${t.name}") (
              builtins.filter (t: builtins.length (builtins.filter (x: x.name == t.name) g.tiles) > 1) g.tiles
            )
          ) allGroups
        )
      );

      # Extra tile icons (name → file) served beside the pack. Brand marks the
      # upstream pack does not carry; the names win over pack files of the
      # same name (the copy below runs after the pack loop).
      extraIconNames = builtins.attrNames cfg.extraIcons;

      # Pack-relative icon names (absolute URLs are external references and
      # stay unverified; extraIcons are local files copied verbatim). Unique
      # so the derivation is input-order independent.
      packIconNames = lib.unique (
        builtins.filter (
          icon: icon != null && !(lib.hasPrefix "http" icon) && !(builtins.elem icon extraIconNames)
        ) (map (t: t.icon or null) allTiles)
      );

      # extraIcons names must be images PapDashboard will serve: the route
      # rejects anything else, and a bad name would 404 the tile silently.
      invalidExtraIconNames = builtins.filter (
        name: builtins.match "[A-Za-z0-9][A-Za-z0-9._-]*\\.(png|svg|webp|jpg|jpeg|gif|avif)" name == null
      ) extraIconNames;

      # The icons the dashboard actually references, copied out of the pack.
      # Building this IS the missing-icon gate: a name the pack does not
      # carry fails the deploy's toplevel build (the unit env references this
      # path, so the gate cannot be skipped) instead of shipping a tile with
      # a broken logo.
      dashboardIcons = pkgs.runCommand "papdashboard-icons" { } ''
        pack="${iconPackSrc}"
        mkdir -p $out
        for name in ${lib.escapeShellArgs packIconNames}; do
          if [ -f "$pack/png/$name" ]; then
            cp "$pack/png/$name" "$out/$name"
          elif [ -f "$pack/svg/$name" ]; then
            cp "$pack/svg/$name" "$out/$name"
          else
            echo "papdashboard: icon '$name' is not in the dashboard-icons pack" >&2
            echo "  available under $pack/png — or use an absolute http(s) URL" >&2
            exit 1
          fi
        done
        ${lib.concatStringsSep "\n" (
          lib.mapAttrsToList (name: source: ''cp "${source}" "$out/${name}"'') cfg.extraIcons
        )}
        cp "$pack/LICENSE" "$out/dashboard-icons-LICENSE"
      '';

      # Extra tile from the services.integration registry fan-out. `icon` is
      # the tile logo: a file name from the bundled dashboard-icons pack
      # (served by PapDashboard from PAP_ICONS_DIR) or an absolute image URL.
      # Names are verified against the pack at build time (dashboardIcons).
      tileJson =
        t:
        {
          inherit (t) name;
        }
        // lib.optionalAttrs (t.href != null) { inherit (t) href; }
        // lib.optionalAttrs (t.description != null) { inherit (t) description; }
        // lib.optionalAttrs (t.checkUrl != null) { inherit (t) checkUrl; }
        // lib.optionalAttrs (t.icon != null) { inherit (t) icon; };

      # Registry fan-out fold: a tile lands in the group whose name matches,
      # or opens a new group at the end. Mirrors homepage.nix's addTile so
      # registry tiles keep their canonical group position; groups whose
      # built-in list is empty are kept in the option default for positioning
      # and filtered here after the fold.
      addTile =
        accGroups: tile:
        let
          groupName = tile.group;
        in
        if lib.any (g: g.name == groupName) accGroups then
          map (g: if g.name == groupName then g // { tiles = g.tiles ++ [ tile ]; } else g) accGroups
        else
          accGroups
          ++ [
            {
              name = groupName;
              tiles = [ tile ];
            }
          ];

      allGroups = builtins.filter (g: g.tiles != [ ]) (
        builtins.foldl' addTile cfg.dashboard.groups cfg.extraTiles
      );

      servicesConfig = (pkgs.formats.json { }).generate "services.json" (
        {
          title = cfg.dashboard.title;
          system = {
            disks = cfg.dashboard.system.disks;
            tempMin = cfg.dashboard.system.tempMin;
            tempMax = cfg.dashboard.system.tempMax;
            warnFrac = cfg.dashboard.system.warnFrac;
            critFrac = cfg.dashboard.system.critFrac;
          };
          groups = map (g: {
            inherit (g) name;
            tiles = map tileJson g.tiles;
          }) allGroups;
        }
        // lib.optionalAttrs (cfg.dashboard.search != null) {
          search = {
            inherit (cfg.dashboard.search) name url;
          };
        }
        // lib.optionalAttrs (cfg.dashboard.bookmarks != [ ]) {
          bookmarks = map (b: {
            inherit (b) name;
            links = map (
              l:
              {
                inherit (l) name;
                inherit (l) href;
              }
              // lib.optionalAttrs (l.abbr != null) { inherit (l) abbr; }
              // lib.optionalAttrs (l.description != null) { inherit (l) description; }
            ) b.links;
          }) cfg.dashboard.bookmarks;
        }
      );

      # Drift guard for the rendered services.json. PapDashboard reads the
      # file ONCE at startup — later drift (empty render, partial write,
      # format regression) leaves the Services tab silently empty until the
      # next restart. This collector folds the file's health into
      # node_exporter textfile metrics so the Gatus check fails closed
      # (metric line absent = red) even when the collector itself dies.
      servicesJsonCheck = pkgs.writeShellApplication {
        name = "papdashboard-services-json-check";
        runtimeInputs = [
          pkgs.jq
          pkgs.coreutils
        ];
        text = ''
          OUT="/var/lib/prometheus-node-exporter/textfile_collectors/papdashboard_services.prom"
          CFG="/etc/papdashboard/services.json"
          # Unique tmp per run (mktemp): a fixed .tmp name collides with
          # stale foreign-owned leftovers in the sticky 1777 textfile dir.
          mkdir -p "/var/lib/prometheus-node-exporter/textfile_collectors"
          TMP="$(mktemp "/var/lib/prometheus-node-exporter/textfile_collectors/papdashboard_services.prom.XXXXXX")"
          chmod 644 "$TMP"
          trap 'rm -f "$TMP"' EXIT

          ok=0
          groups=0
          tiles=0
          icons=0
          icons_ok=0
          # Single parse gate: jq -e exits non-zero on invalid JSON or a
          # false expression, so the counting jq below only runs on a
          # verified-parsable file (set -e would abort the unit on an
          # unguarded failing assignment otherwise).
          if [ -r "$CFG" ] && jq -e '(.groups | type == "array") and (.groups | length > 0)' "$CFG" >/dev/null 2>&1; then
            groups="$(jq -r '.groups | length' "$CFG" 2>/dev/null || echo 0)"
            tiles="$(jq -r '[.groups[]? | (.tiles // []) | length] | add // 0' "$CFG" 2>/dev/null || echo 0)"
            icons="$(jq -r '[.groups[]? | (.tiles // [])[] | select(.icon != null and .icon != "")] | length' "$CFG" 2>/dev/null || echo 0)"
            if [ "$groups" -gt 0 ] && [ "$tiles" -gt 0 ]; then
              ok=1
            fi
            # Icon coverage (the 2026-10-17 "logos went dark" class): the
            # capability is healthy only when EVERY tile resolves a logo.
            if [ "$tiles" -gt 0 ] && [ "$icons" -eq "$tiles" ]; then
              icons_ok=1
            fi
          fi

          {
            echo "# HELP papdashboard_services_json_ok Rendered services.json readable, valid JSON, and non-empty (1 = healthy)"
            echo "# TYPE papdashboard_services_json_ok gauge"
            echo "papdashboard_services_json_ok $ok"
            echo "# HELP papdashboard_services_json_groups Tile groups in the rendered services.json"
            echo "# TYPE papdashboard_services_json_groups gauge"
            echo "papdashboard_services_json_groups $groups"
            echo "# HELP papdashboard_services_json_tiles Dashboard tiles in the rendered services.json"
            echo "# TYPE papdashboard_services_json_tiles gauge"
            echo "papdashboard_services_json_tiles $tiles"
            echo "# HELP papdashboard_services_json_icons Tiles carrying a tile icon"
            echo "# TYPE papdashboard_services_json_icons gauge"
            echo "papdashboard_services_json_icons $icons"
            echo "# HELP papdashboard_services_json_icons_ok 1 when every tile carries an icon (coverage complete)"
            echo "# TYPE papdashboard_services_json_icons_ok gauge"
            echo "papdashboard_services_json_icons_ok $icons_ok"
          } >"$TMP"

          mv "$TMP" "$OUT"
        '';
      };

      # The drift check probes the host's node_exporter /metrics (same
      # surface as every other textfile-metric check); fall back to the
      # registered port for hosts without the signoz exporter module.
      nodeExporterPort = config.services.prometheus.exporters.node.port or ports.signoz-node-exporter;
    in
    {
      # The PAP_* environment contract + unit skeleton live upstream —
      # importing it here makes inputs.papdashboard the single source of
      # that truth (enable, package, port, environment, dbPath, llm.*,
      # insight.*, notifySourceApps, servicesConfig, iconsDir,
      # environmentFiles, otelEndpoint, extraEnvironment).
      imports = [ inputs.papdashboard.nixosModules.default ];

      options.services.papdashboard = {
        # Services dashboard surface (the former homepage-dashboard, merged
        # 2026-09): rendered to /etc/papdashboard/services.json and consumed
        # via PAP_SERVICES_CONFIG. Tile status is probed SERVER-SIDE by
        # PapDashboard itself (http probes against href; ≥500 = down);
        # uptime history stays with Gatus.
        # Tile icons served from /icons/ beside the dashboard-icons pack
        # (PAP_ICONS_DIR). For brand marks the upstream pack does not carry —
        # e.g. "monitor365.svg" — so a tile shows a product's real logo from a
        # Nix-store path: no runtime dependency on the linked service, no
        # external URL and no CSP exception.
        extraIcons = lib.mkOption {
          type = lib.types.attrsOf lib.types.path;
          default = { };
          description = ''
            Additional tile icons as an attrset of file name → file path. The
            name is what a tile's `icon` references; it is served from
            /icons/ next to the dashboard-icons pack and matched at build time
            by building dashboardIcons. Names must end in png, svg, webp, jpg,
            jpeg, gif or avif; a name that also exists in the pack is
            overridden by the entry here.
          '';
        };
        extraTiles = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption {
                  type = lib.types.str;
                  description = "Tile label shown on the dashboard";
                };
                group = lib.mkOption {
                  type = lib.types.str;
                  description = ''
                    Dashboard group the tile belongs to (existing group name
                    appends to that group; any other name opens a new group).
                  '';
                };
                href = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "Link target; also the default probe URL when set. Omit it for a monitored-only tile (not clickable, probed through checkUrl) or for a tile that is not probed";
                };
                description = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "Tile subtitle";
                };
                icon = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = ''
                    Tile logo: a file name from the bundled dashboard-icons
                    pack (e.g. "miniflux.png"; served at /icons/) or an
                    absolute http(s) image URL. Null renders the tile
                    monogram. Names are checked against the pack at build
                    time — see dashboardIcons in this module.
                  '';
                };
                checkUrl = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = ''
                    Override probe URL for metrics-only registry tiles (the
                    built-in groups' tile type has the same field).
                  '';
                };
              };
            }
          );
          default = [ ];
          description = "Registry-managed dashboard tiles (services.integration fan-out)";
        };

        dashboard = {
          title = lib.mkOption {
            type = lib.types.str;
            default = config.networking.hostName;
            defaultText = lib.literalExpression "config.networking.hostName";
            description = "Dashboard title.";
          };

          search = lib.mkOption {
            type = lib.types.nullOr (
              lib.types.submodule {
                options = {
                  name = lib.mkOption {
                    type = lib.types.str;
                    description = "Provider label shown in the search box";
                  };
                  url = lib.mkOption {
                    type = lib.types.str;
                    description = "Search URL template ending in the query parameter (e.g. …/search?q=)";
                  };
                };
              }
            );
            default = {
              name = if searxEnabled then "SearXNG" else "DuckDuckGo";
              url = if searxEnabled then "https://search.${domain}/search?q=" else "https://duckduckgo.com/?q=";
            };
            description = "Quick-search provider (SearXNG when enabled, DuckDuckGo otherwise).";
          };

          system = {
            disks = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [
                "/"
                "/data"
                "/mnt/pool"
              ];
              description = ''
                Filesystem paths shown in the stats strip. /data is a separate
                BTRFS partition (Docker volumes, Immich DB, AI models); /mnt/pool
                is the 2×16TB BTRFS RAID1 HDD pool receiving ALL backups
                (btrbk sends, forgejo/pocket-id dumps, Docker pg_dumps,
                Drive mirror): the highest-stakes mount on the box.
              '';
            };
            tempMin = lib.mkOption {
              type = lib.types.number;
              default = 30;
              description = ''
                Temperature gauge lower bound (°C). Strix Halo (AMD Ryzen AI
                Max+ 395) idles ~50°C, full load 90-95°C — bounds below color
                the gauge green/yellow/red.
              '';
            };
            tempMax = lib.mkOption {
              type = lib.types.number;
              default = 95;
              description = "Temperature gauge upper bound (°C).";
            };
            warnFrac = lib.mkOption {
              type = lib.types.float;
              default = 0.8;
              description = ''
                Disk bar amber threshold as a fraction of total bytes
                (PapDashboard default 0.8 when unset).
              '';
            };
            critFrac = lib.mkOption {
              type = lib.types.float;
              default = 0.9;
              description = ''
                Disk bar red threshold as a fraction of total bytes; must be
                >= warnFrac (PapDashboard validates the pair at startup).
              '';
            };
          };

          groups = lib.mkOption {
            type = lib.types.listOf (
              lib.types.submodule {
                options = {
                  name = lib.mkOption {
                    type = lib.types.str;
                    description = "Group heading on the dashboard";
                  };
                  tiles = lib.mkOption {
                    type = lib.types.listOf (
                      lib.types.submodule {
                        options = {
                          name = lib.mkOption {
                            type = lib.types.str;
                            description = "Tile label";
                          };
                          href = lib.mkOption {
                            type = lib.types.nullOr lib.types.str;
                            default = null;
                            description = "Link target; also the default probe URL when set. Omit it for a monitored-only tile (not clickable, probed through checkUrl) or for a tile that is not probed";
                          };
                          description = lib.mkOption {
                            type = lib.types.nullOr lib.types.str;
                            default = null;
                            description = "Tile subtitle";
                          };
                          checkUrl = lib.mkOption {
                            type = lib.types.nullOr lib.types.str;
                            default = null;
                            description = "Override probe URL (default: href)";
                          };
                          icon = lib.mkOption {
                            type = lib.types.nullOr lib.types.str;
                            default = null;
                            description = ''
                              Tile logo (dashboard-icons pack file name or an
                              absolute image URL); null renders the monogram.
                              Same contract as extraTiles' icon.
                            '';
                          };
                        };
                      }
                    );
                    default = [ ];
                    description = "Tiles in this group";
                  };
                };
              }
            );
            default = [
              {
                name = "Infrastructure";
                tiles = [
                  {
                    name = "Caddy";
                    description = "Reverse Proxy";
                    checkUrl = "http://127.0.0.1:${toString ports.caddy-metrics}/metrics";
                    icon = "caddy.png";
                  }
                  # PostgreSQL and Redis have no page to link to: both are
                  # monitored-only tiles (no href, not clickable) and carry
                  # a live dot through the services.infra-health bridge (see
                  # infraHealthUrl). Gatus owns the alerting on the same
                  # routes.
                  {
                    name = "PostgreSQL";
                    description = "Database Server";
                    icon = "postgres.png";
                    checkUrl = infraHealthUrl "/postgres";
                  }
                  {
                    name = "Redis";
                    description = "Cache (Immich, Paperless)";
                    icon = "redis.png";
                    checkUrl = infraHealthUrl "/redis";
                  }
                  # Pocket ID and DNS Blocker tiles REMOVED 2026-10-25: both
                  # moved to their services.integration registry entries
                  # (pocket-id.nix / dns-blocker.nix homepage) when the
                  # entries gained subdomains per the §g.2/§g.3 owner answers.
                  # The floated PapDashboard binary refuses duplicate names
                  # per group (Immich/Forgejo precedent, start-limit-hit).
                ];
              }
              # Kept (even when empty) so registry tiles land in their
              # canonical group position — a registry-only group would
              # otherwise open at the end of the dashboard.
              {
                name = "Sync & Backup";
                tiles = [ ];
              }
              {
                name = "Media";
                # Immich and EMEET PIXY arrive via the services.integration
                # registry fan-out (immich.nix / emeet-pixyd.nix homepage).
                # The manual tiles were removed (Paperless 2026-12-07: it
                # duplicated the registry tile under a second group); the
                # Paperless tile itself sits in Files since 2026-12-19.
                tiles = [ ];
              }
              # Kept (even when empty) so registry tiles land in their
              # canonical group position — Forgejo arrives via the
              # services.integration registry fan-out (forgejo.nix homepage,
              # Development, with href). The manual tile was removed
              # 2026-10-25: it duplicated the registry tile and the floated
              # PapDashboard binary refuses duplicate names per group
              # (start-limit-hit, journal 2026-10-25 14:30).
              {
                name = "Development";
                tiles = [ ];
              }
              {
                name = "AI";
                tiles = [ ];
              }
              {
                name = "Monitoring";
                tiles = [
                  {
                    name = "Node Exporter";
                    description = "System Metrics (CPU, RAM, Disk, Network)";
                    checkUrl = "http://127.0.0.1:${toString nodeExporterPort}/metrics";
                    icon = "prometheus.png";
                  }
                  # dnsblockd and EMEET PIXY tiles REMOVED 2026-10-17: both
                  # were unlinked, probe-only halves of tiles that exist
                  # elsewhere. dnsblockd merged into the DNS Blocker tile
                  # (registry-owned since 2026-10-25, dns-blocker.nix
                  # homepage); EMEET PIXY arrives via the
                  # services.integration registry fan-out (emeet-pixyd.nix
                  # homepage, Media, with href).
                  # GeoMetrikks, systemd-graph and systemd-timer-monitor
                  # arrive here too: the former "Review Tools" group was
                  # folded into Monitoring on 2026-12-19 (owner grouping).
                ];
              }
              # Kept (even when empty) so registry tiles land in their
              # canonical group position — Reports, SearXNG and Summit
              # Planner arrive via the services.integration registry fan-out
              # (reports-system.nix / searxng.nix / summit-planner.nix
              # homepage). The manual Taskwarrior and OpenSEO tiles were
              # removed 2026-10-25: they duplicated the registry tiles (§g.2
              # registration) and the floated PapDashboard binary refuses
              # duplicate names per group (Immich/Forgejo precedent,
              # start-limit-hit).
              {
                name = "Productivity";
                tiles = [ ];
              }
              # The groups below opened at the end of the dashboard in
              # arrival order until 2026-12-19 (owner grouping): listed
              # here, each keeps its position. "Career & CRM" holds CV,
              # CV Agent and Kith CRM; "Marketing" holds OpenSEO.
              {
                name = "Career & CRM";
                tiles = [ ];
              }
              {
                name = "Marketing";
                tiles = [ ];
              }
              {
                name = "Finance";
                tiles = [ ];
              }
              {
                name = "Files";
                tiles = [ ];
              }
              {
                name = "Utilities";
                tiles = [ ];
              }
            ];
            description = ''
              Dashboard groups in display order. The tiles themselves arrive
              via the services.integration registry fan-out (extraTiles), not
              here: a registry tile lands in the group whose name equals its
              homepage.group, and a tile naming a group that is not in this
              list opens a new group at the end. Every group in use is
              therefore listed (most empty) so that its position is fixed.
            '';
          };

          bookmarks = lib.mkOption {
            type = lib.types.listOf (
              lib.types.submodule {
                options = {
                  name = lib.mkOption {
                    type = lib.types.str;
                    description = "Bookmark group label";
                  };
                  links = lib.mkOption {
                    type = lib.types.listOf (
                      lib.types.submodule {
                        options = {
                          name = lib.mkOption {
                            type = lib.types.str;
                            description = "Link label";
                          };
                          abbr = lib.mkOption {
                            type = lib.types.nullOr lib.types.str;
                            default = null;
                            description = "Two-letter chip abbreviation";
                          };
                          href = lib.mkOption {
                            type = lib.types.str;
                            description = "Link target";
                          };
                          description = lib.mkOption {
                            type = lib.types.nullOr lib.types.str;
                            default = null;
                            description = "Link tooltip";
                          };
                        };
                      }
                    );
                    description = "Links in this group";
                  };
                };
              }
            );
            default = [
              {
                name = "Infrastructure";
                links = [
                  {
                    name = "Pocket-ID";
                    abbr = "PI";
                    href = svcUrl "auth";
                    description = "Passkey OIDC login";
                  }
                  {
                    name = "Gatus";
                    abbr = "GA";
                    href = svcUrl "status";
                    description = "Service uptime dashboard";
                  }
                  {
                    name = "SigNoz";
                    abbr = "SN";
                    href = svcUrl "signoz";
                    description = "Traces, metrics, logs";
                  }
                ];
              }
              {
                name = "Development";
                links = [
                  {
                    name = "Forgejo";
                    abbr = "FJ";
                    href = svcUrl "forgejo";
                    description = "Git forge";
                  }
                  {
                    name = "GitHub";
                    abbr = "GH";
                    href = "https://github.com/LarsArtmann";
                    description = "LarsArtmann GitHub";
                  }
                  {
                    name = "NixOS Options";
                    abbr = "NX";
                    href = "https://search.nixos.org/options";
                    description = "NixOS option search";
                  }
                  {
                    name = "Nix Package Search";
                    abbr = "NP";
                    href = "https://search.nixos.org/packages";
                    description = "Find packages";
                  }
                ];
              }
              {
                name = "Search";
                links = [
                  {
                    name = "DuckDuckGo";
                    abbr = "DD";
                    href = "https://duckduckgo.com";
                    description = "Privacy-first search";
                  }
                  {
                    name = "Kagi";
                    abbr = "KG";
                    href = "https://kagi.com";
                    description = "Paid, no-ads search";
                  }
                ]
                ++ lib.optional searxEnabled {
                  name = "SearXNG";
                  abbr = "SX";
                  href = svcUrl "search";
                  description = "Self-hosted metasearch";
                };
              }
            ];
            description = "Bookmark chip rows shown under the tiles.";
          };
        };
      };

      config = lib.mkIf cfg.enable {
        # Site values for the upstream-owned options (the environment
        # contract this deployment runs with; llm.* point at the FastFlowLM
        # NPU sidecar, insight evidence walks the three alert-path units +
        # node_exporter, secrets ride the sops-rendered env template).
        services.papdashboard = {
          package = papdashboardPkg;
          port = ports.papdashboard;
          llm = {
            baseUrl = "http://127.0.0.1:${toString ports.fastflowlm}/v1";
            model = "qwen3.6-moe:35b-a3b";
          };
          insight = {
            journalUnits = [
              "gatus.service"
              "caddy.service"
              "dnsblockd.service"
            ];
            evidenceURLs = [
              "node-metrics=http://localhost:${toString ports.signoz-node-exporter}/metrics"
            ];
          };
          servicesConfig = "/etc/papdashboard/services.json";
          iconsDir = dashboardIcons;
          environmentFiles = [ config.sops.templates."papdashboard-env".path ];
          # OTel traces → local SigNoz OTLP/HTTP collector (Go otlptracehttp,
          # bare host:port). Noop until the binary links the otel package.
          otelEndpoint = "localhost:${toString ports.signoz-otlp-http}";
          extraEnvironment.GOMEMLIMIT = "384MiB";
          # Two-node federation posture (plan 2026-11-16 00-37): this host is
          # the PRIMARY — it runs the side-effectful workers and forwards its
          # event log to the pbx-artmann replica over the NetBird mesh (F0.1
          # live-confirmed: pbx 100.112.17.187, P2P direct). The peer key is
          # the replica's own PAP_API_KEY (one machine key guards every keyed
          # route), rendered by sops as a LoadCredential — the module passes
          # it as PAP_FED_KEY_FILE=%d/pap-fed-key, never into the store.
          # The pbx replica deploy landed 2026-11-21, so a climbing
          # papdashboard_fed_errors_total or a red gatus replica tile is a
          # real replication outage, not a transitional state (runbook:
          # docs/services/papdashboard.md, "Federation incident triage").
          federation = {
            enable = true;
            role = "primary";
            peerUrl = "http://100.112.17.187:${toString ports.papdashboard-pbx-replica}";
            nodeId = "evo-x2";
            keyFile = config.sops.secrets."papdashboard_federation_key".path;
          };
        };

        # Eval-time gate on the tile-icon FORM (existence is checked by
        # building dashboardIcons): PapDashboard validates icons at startup
        # and refuses to start on anything that is neither an http(s) URL nor
        # a pack file name, so a stale mdi-*/bare-word icon would take the
        # whole dashboard down at the next restart.
        assertions = [
          {
            assertion = invalidIconTiles == [ ];
            message = "services.papdashboard: tile icon(s) must be a dashboard-icons pack file name (e.g. \"miniflux.png\") or an http(s) URL. Offending tiles: ${
              lib.concatStringsSep "; " (map (t: "${t.name} → ${toString (t.icon or null)}") invalidIconTiles)
            }";
          }
          {
            assertion = invalidExtraIconNames == [ ];
            message = "services.papdashboard.extraIcons: icon names must be image file names ending in png/svg/webp/jpg/jpeg/gif/avif (PapDashboard's /icons/ route rejects anything else). Offending: ${lib.concatStringsSep ", " invalidExtraIconNames}";
          }
          {
            assertion = duplicateTileNames == [ ];
            message = "services.papdashboard: tile names must be unique within a group — PapDashboard refuses to start on duplicates (exit 75 → start-limit-hit). Offending tiles: ${lib.concatStringsSep ", " duplicateTileNames}";
          }
        ];

        # Fleet layer on the UPSTREAM-owned unit: the secret-presence gate,
        # the services.json restart trigger, and the fleet harden/io tier.
        # (DynamicUser, StateDirectory, the systemd-journal supplementary
        # group, and the start-limit window come from upstream.)
        systemd.services.papdashboard = {
          inherit onFailure;
          restartTriggers = [ servicesConfig ];
          serviceConfig = lib.mkMerge [
            { ExecStartPre = [ "${checkEnv}/bin/check-papdashboard-env" ]; }
            # ProtectSystem/ProtectHome passed INTO harden so they match the
            # upstream unit's own mkDefault strict/read-only — equal values
            # merge clean (strict vs the old full is the upstream contract).
            # 640M (was 512M): the 2026-10-10 §17 runtime-throttle triage
            # re-read found the render working set pinned at the old 410M
            # MemoryHigh (cur 405M, peak 412M, ~23k throttle events in the
            # first post-restart hour) — every panel render paid reclaim
            # churn at the ceiling. 512M high (80% of 640M) clears the
            # pinned set with real headroom.
            (harden {
              MemoryMax = "640M";
              ProtectSystem = "strict";
              ProtectHome = "read-only";
            })
            (serviceDefaults { })
            ioTier.background
          ];
        };

        # Drift-guard collector: folds the rendered services.json health
        # into node_exporter textfile metrics (see servicesJsonCheck).
        systemd.services.papdashboard-services-json-check = {
          description = "PapDashboard services.json drift check for node_exporter textfile";
          inherit onFailure;
          serviceConfig = {
            Type = "oneshot";
            ExecStart = lib.getExe servicesJsonCheck;
          };
        };

        systemd.timers.papdashboard-services-json-check = {
          description = "Check PapDashboard services.json every 60s";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "30s";
            OnUnitActiveSec = "60s";
          };
        };

        # Services dashboard config consumed by the unit (PAP_SERVICES_CONFIG
        # above). Store-path symlink: world-readable by construction, no
        # secrets in the file.
        environment.etc."papdashboard/services.json".source = servicesConfig;

        # Service-integration registry entry: fans out to the Caddy vHost
        # (Layer 2 SSO — the ONLY auth layer on the browser surface since the
        # upstream auth re-pin 2026-10-08; the app-level key gate covers the
        # machine surface only) and the Gatus /api/health
        # check. The dashboard IS this service, so it carries no dashboard
        # tile of its own (noDashboardTile opt-out below).
        services.integration = lib.optionalAttrs (options ? services.integration) {
          papdashboard = {
            inherit (cfg) enable;
            subdomain = "dash";
            inherit (cfg) port;
            vHost.layer = "protected";
            # The dashboard IS this service — a self-tile is a navigation
            # no-op (tile-coverage opt-out; see integration.nix assertion).
            noDashboardTile = true;
            checks = [
              {
                name = "PapDashboard";
                group = "Monitoring";
                url = "http://localhost:${toString cfg.port}/api/health";
                interval = "60s";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 500"
                ];
                alert = "PapDashboard alert hub down — alert lifecycle UI and NPU insights unavailable (raw Discord alerts still flow)";
              }
              {
                name = "PapDashboard Services JSON";
                group = "Monitoring";
                url = "http://localhost:${toString nodeExporterPort}/metrics";
                interval = "5m";
                # Asserted-1 anchored pair (docs/agents/monitoring.md pat() rules): the
                # != 0 arm is line-anchored on the trailing newline so a
                # HELP comment can never phantom-green it, and the == arm
                # proves the metric line exists at all — a dead collector
                # fails closed instead of freezing at its last values. The
                # icons_ok pair re-applies the same rules to tile-icon
                # coverage (a tile losing its logo goes red within 5 min
                # instead of silently rendering monograms).
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] != pat(*papdashboard_services_json_ok 0\n*)"
                  "[BODY] == pat(*\npapdashboard_services_json_ok *)"
                  "[BODY] != pat(*papdashboard_services_json_icons_ok 0\n*)"
                  "[BODY] == pat(*\npapdashboard_services_json_icons_ok *)"
                ];
                alert = "PapDashboard services.json drift — rendered config missing, unparsable, empty, or a tile lost its icon coverage, so the Services tab serves no (or logo-less) tiles until the unit restarts. Check: systemctl status papdashboard-services-json-check; ls -la /etc/papdashboard/services.json; curl -s localhost:9100/metrics | grep papdashboard_services_json_icons";
              }
              {
                # F3.1d warn leg: replication lag over 60s means the replica
                # is falling behind the primary (dead/slow peer, wedged
                # forwarder). The lag gauge is quiet-log-aware upstream, so
                # an idle dashboard can never trip this — firing means real
                # backlog. Reads stay available on the replica up to the
                # watermark; freshness beyond 60s is the degradation.
                name = "PapDashboard Federation Lag";
                group = "Monitoring";
                url = "http://localhost:${toString cfg.port}/api/health";
                interval = "60s";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY].federation.lagSeconds < 60"
                ];
                alert = "PapDashboard federation lag over 60s — the pbx replica is falling behind (dead peer, wedged forwarder, or SQLite contention). Check: curl -s localhost:${toString cfg.port}/api/health | jq .federation; journalctl -u papdashboard -n 50 | grep -i fed";
              }
              {
                # F2.2c: the PRIMARY observes the REPLICA over the mesh. The
                # pbx-artmann deploy landed 2026-11-21 (first green in the
                # alert-relay journal): red now means the always-readable
                # dashboard is unreachable. A mesh path outage self-heals
                # while the incident sink still mints a fix task for its
                # trigger (resolves are never incidents), so a re-dispatch
                # reads the relay journal first (runbook: "Federation
                # incident triage").
                name = "PapDashboard Replica (pbx)";
                group = "Monitoring";
                url = "http://100.112.17.187:${toString ports.papdashboard-pbx-replica}/api/health";
                interval = "60s";
                conditions = [
                  "[STATUS] == 200"
                ];
                alert = "PapDashboard pbx replica unreachable over the NetBird mesh: the always-readable failover dashboard is down. Check netbird status on both nodes, then ssh pbx systemctl status papdashboard. NetBird Control Plane checks red in the same window mean the path to the pbx VPS is down, not the replica unit (docs/services/papdashboard.md, Federation incident triage)";
              }
            ];
          };
        };
      };
    };
}
