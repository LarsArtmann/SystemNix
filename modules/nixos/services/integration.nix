# Central service-integration registry: ONE entry per service fans out to
# every cross-cutting surface a SystemNix service must plug into:
#
#   services.integration.<name> = {
#     subdomain = "rss";              # DNS guard + vHost hostname + tile href
#     port = ports.miniflux;          # vHost backend + relative health URLs
#     vHost.layer = "plain";          # "plain" (Layer 0/1) | "protected" (Layer 2)
#     checks = [ { ... } ];           # Gatus endpoints (auto Discord alerting)
#     homepage = { ... };             # dashboard tile (historical name —
#                                     # feeds the PapDashboard services tab
#                                     # via services.papdashboard.extraTiles)
#     backup = { ... };               # backup-coordination freshness entry
#     monitored = true;               # system-health unit-state metrics
#     otel = { ... };                 # OTEL env + signoz-coverage registration
#     oidc = { ... };                 # Pocket ID client registration
#   };
#
# Service modules declare their entry inside their own `mkIf cfg.enable`
# block (a disabled service's entry vanishes). The fan-out below is guarded
# per consumer so a host importing only a subset of modules still evaluates.
#
# What still belongs ELSEWHERE (by design):
#   - the port itself: lib/ports.nix (the registry only consumes it)
#   - the DNS record: platforms/common/dns-local.nix — the shared file is the
#     cross-host truth (rpi3-dns serves the same list); this module ASSERTS
#     consistency so a forgotten entry fails `nix flake check` instead of
#     silently NXDOMAINing.
#   - the systemd unit, hardening, and sops secrets: the service module.
_: {
  flake.nixosModules.integration =
    {
      config,
      lib,
      options,
      ...
    }:
    let
      cfg = config.services.integration;
      inherit (config.networking) domain;
      inherit (import ../../../lib/default.nix lib)
        mkHttpCheck
        discordAlert
        ports
        serviceTypes
        ;
      dnsLocalSubdomains = (import ../../../platforms/common/dns-local.nix).localSubdomains;

      enabledEntries = lib.filterAttrs (_: e: e.enable) cfg;

      unitOf = name: e: if e.unit != null then e.unit else name;

      vhostEntries = lib.filterAttrs (
        _: e: e.subdomain != null && e.vHost.layer != "none" && (e.port != null || e.vHost.root != null)
      ) enabledEntries;

      # Relative check URLs resolve against the entry's port; absolute URLs
      # (tcp://, https://, other hosts) pass through verbatim.
      checkUrl =
        _name: e: check:
        if check.url != null then check.url else "http://127.0.0.1:${toString e.port}${check.path}";

      entryChecks = lib.concatLists (
        lib.mapAttrsToList (name: e: map (check: { inherit name e check; }) e.checks) enabledEntries
      );

      # Alerting is default-ON (docs/agents/integration-registry.md: every service must be monitored):
      # a check without an explicit alert description gets an auto-generated
      # one; set `alert = ""` explicitly for a deliberately silent check.
      # The threshold rides the alert entry itself: gatus lets each alert
      # carry `failure-threshold`, which overrides the provider's
      # default-alert for that endpoint.
      discordAlertAfter = desc: threshold: [
        (
          {
            type = "discord";
            description = desc;
          }
          // lib.optionalAttrs (threshold != null) { failure-threshold = threshold; }
        )
      ];

      isKnownRed = check: check.knownRed != null;

      checkName =
        check: if isKnownRed check then "${check.name} (KNOWN-RED: ${check.knownRed})" else check.name;

      checkAlert =
        name: e: check:
        let
          alertAfter = desc: discordAlertAfter desc check.alertFailureThreshold;
        in
        # A known-red check never pages (see the knownRed option).
        if isKnownRed check then
          [ ]
        else if check.alert != null && check.alert != "" then
          alertAfter check.alert
        else if check.alert == "" then
          [ ]
        else if e.subdomain != null then
          alertAfter "${check.name} down — ${e.subdomain}.${domain} unreachable"
        else
          alertAfter "${check.name} (unit ${unitOf name e}) failed";

      otelEntries = lib.filterAttrs (_: e: e.otel != null) enabledEntries;

      otelEndpoint =
        shape:
        if shape == "grpc-url" then
          "http://localhost:${toString ports.signoz-otlp-grpc}"
        else if shape == "http-url" then
          "http://localhost:${toString ports.signoz-otlp-http}"
        else
          "localhost:${toString ports.signoz-otlp-http}";

      # Maps a registry entry's `homepage` field to a dashboard tile. The
      # registry key keeps its historical name; the consumer is the
      # PapDashboard services tab (papdashboard.nix extraTiles fold). Tile
      # `name`/`group` are optional: a null name derives from the subdomain
      # (the web identity — falls back to the entry key for headless tiles),
      # a null group lands in the default "Services" group, and href already
      # derives from the subdomain — so a minimal tile is one line:
      #   homepage = { icon = "miniflux.png"; };
      # (icon stays mandatory — the tile-icon assertion below.)
      dashboardTile = name: e: {
        name =
          if e.homepage.name != null then
            e.homepage.name
          else if e.subdomain != null then
            e.subdomain
          else
            name;
        group = if e.homepage.group != null then e.homepage.group else "Services";
        href =
          if e.homepage.href != null then
            e.homepage.href
          else if e.subdomain != null then
            "https://${e.subdomain}.${domain}"
          else
            null;
        inherit (e.homepage) description icon;
        inherit (e.homepage) checkUrl;
      };

      backupEntries = lib.filterAttrs (_: e: e.backup != null) enabledEntries;
      monitoredEntries = lib.filterAttrs (_: e: e.monitored) enabledEntries;
      oidcEntries = lib.filterAttrs (_: e: e.oidc != null) enabledEntries;

      # Dashboard-tile coverage: web-facing entries (subdomain set) are
      # EXPECTED to carry a tile; `noDashboardTile = true` is the explicit,
      # comment-justified opt-out (lives on the entry, dies with it — no
      # central table to go stale). See the assertions below.

      # Web-facing = subdomain set: the entry publishes a vHost (or at least
      # DNS + tile semantics per vHost.layer "none"), so a dashboard visitor
      # expects to reach it from the Services tab.
      webFacingEntries = lib.filterAttrs (_: e: e.subdomain != null) enabledEntries;

      # Entries violating the doctrine: web-facing but tile-less, unless
      # explicitly opted out with a justified noDashboardTile.
      missingTiles = lib.filterAttrs (_: e: e.homepage == null && !e.noDashboardTile) webFacingEntries;

      # Entries carrying BOTH the opt-out and a tile: the flag is only
      # consulted for tile-less entries, so the pair silently renders the
      # tile while a comment claims "no tile, justified" — a contradiction
      # that must fail eval instead of compiling (assertion below).
      contradictoryOptOuts = lib.filterAttrs (
        _: e: e.noDashboardTile && e.homepage != null
      ) enabledEntries;

      # Registry tiles without an icon — a cosmetic gap (monogram
      # fallback), so it WARNS at eval (owner directive 2026-10-25: warn,
      # don't fail) instead of failing the build; the §16 pre-deploy
      # inventory gate and the icons_ok Gatus check remain the hard blocks.
      iconlessTiles = lib.filterAttrs (
        _: e: e.homepage != null && e.homepage.icon == null
      ) enabledEntries;

      # Tiles that ship their own mark: homepage.iconFile (the file) is
      # copied into the icon pack under homepage.icon (the name the tile
      # references). A mark can only land under a pack-style name: a null
      # icon renders the monogram and an http(s) icon is fetched from that
      # URL, so the file would be dead weight. The fan-out below copies only
      # the pack-named marks (a null name aborts evaluation before any
      # assertion could explain it); the two assertions below report the rest.
      hasPackIconName = e: lib.isString e.homepage.icon && !lib.hasPrefix "http" e.homepage.icon;

      packNamedIconFiles = lib.filterAttrs (
        _: e: e.homepage != null && e.homepage.iconFile != null && hasPackIconName e
      ) enabledEntries;

      danglingIconFiles = lib.filterAttrs (
        _: e: e.homepage != null && e.homepage.iconFile != null && !hasPackIconName e
      ) enabledEntries;

      # Icon name -> the mark files shipped under it.
      marksByIconName = lib.foldl' (
        acc: e:
        acc
        // {
          ${e.homepage.icon} = (acc.${e.homepage.icon} or [ ]) ++ [ (toString e.homepage.iconFile) ];
        }
      ) { } (lib.attrValues packNamedIconFiles);

      # One icon-pack name holds one file. Entries that ship the SAME file
      # under one name are fine (two tiles of one product); a second, different
      # mark would leave all but one of them showing a foreign logo.
      collidingIconNames = lib.filter (icon: lib.length (lib.unique marksByIconName.${icon}) > 1) (
        lib.attrNames marksByIconName
      );

      collidingIconFiles = lib.filterAttrs (
        _: e: lib.elem e.homepage.icon collidingIconNames
      ) packNamedIconFiles;
    in
    {
      options.services.integration = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule (_: {
            options = {
              enable = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = ''
                  Whether this entry's fan-out is active. Service modules
                  typically define the whole entry inside `lib.mkIf cfg.enable`
                  instead; this switch covers entries declared unconditionally
                  (e.g. from configuration.nix).
                '';
              };

              unit = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = ''
                  Systemd unit name for monitored/otel fan-out. Defaults to
                  the entry's attribute name.
                '';
              };

              subdomain = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = ''
                  DNS subdomain under networking.domain (served by dnsblockd
                  via platforms/common/dns-local.nix). MUST be listed there —
                  enforced by an eval-time assertion (rpi3-dns serves the same
                  shared list, so the file stays the cross-host truth).
                  Drives the vHost hostname and the homepage tile href.
                '';
              };

              port = lib.mkOption {
                type = lib.types.nullOr lib.types.port;
                default = null;
                description = "Backend port (from lib/ports.nix) for the vHost and relative check URLs";
              };

              vHost.hostOverride = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = ''
                  Rewrite the upstream Host header to this value (Caddy
                  header_up Host <value>). For loopback-bound apps whose own
                  guards reject non-localhost Hosts (bank-sync's DNS-rebinding
                  guard class) while the vHost name stays banksync.<domain>.

                  Blast radius for future override-adders: the backend's
                  Host-based origin contracts see the OVERRIDDEN value, not
                  the public vHost name — same-origin/CSRF layers (CV's
                  OriginCheck allowlist class, nosurf) and rebinding guards
                  all key on this header. Audit existing consumers before
                  adding one (F71 2026-10-26: bank-sync was the only one;
                  re-grep `hostOverride` across modules/nixos/services when
                  extending) and update docs/services/caddy.md's F71 row.
                '';
              };

              vHost.layer = lib.mkOption {
                type = lib.types.enum [
                  "plain"
                  "protected"
                  "none"
                ];
                default = "protected";
                description = ''
                  "protected" = Layer 2 (oauth2-proxy forward-auth for
                  external clients, LAN bypass) — for apps without their own
                  auth. "plain" = Layer 0/1 direct reverse_proxy — LAN-only
                  UIs and apps with native OIDC (forward-auth would
                  double-auth). "none" = no vHost (DNS/homepage only).
                '';
              };

              vHost.root = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = ''
                  Serve a STATIC directory (caddy file_server) instead of
                  reverse_proxying a port — for prebuilt sites converged by
                  a sync unit (architecture-catalog pattern). Layer semantics
                  still apply ("protected" = forward-auth for external + LAN
                  bypass). With root set, `port` may stay null; the check
                  URLs must then be absolute (https://<sub>.<domain>/…).
                '';
              };

              vHost.frameAncestors = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
                description = ''
                  Origins (full https://host form) allowed to EMBED this
                  vHost in an iframe. Non-empty makes Caddy drop the global
                  X-Frame-Options SAMEORIGIN for this site and default a
                  Content-Security-Policy frame-ancestors allowlist
                  ('self' + the listed origins). Consumer: signoz frames
                  the ai-meter viewer (ai-meter.<domain> embeds the
                  ai-meter SigNoz dashboard).
                '';
              };

              vHost.probePaths = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
                description = ''
                  Paths answered by Caddy itself with 200 "ok", ahead of every
                  auth/proxy handle. For on-demand / socket-activated backends
                  whose tile probe would otherwise wake the backend on every
                  sweep: point `homepage.checkUrl` at one of these instead of
                  the proxied root (llama-chat, 2026-11-28 — the 30 s tile
                  probe to `/` kept the 23.4 GB model resident forever and the
                  idle TTL never expired).
                '';
              };

              vHost.rootRedirect = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = ''
                  Path on this vHost that a request for its root is sent to:
                  the edge answers `GET /` with a 302 to it, ahead of the
                  proxy, on every layer. For an API-only service whose
                  backend has no page at `/` (its own 404 is by design):
                  the dashboard tile's default href and a typed URL both land
                  on the root, and without this they end in that 404
                  (paperless-facts, 2026-12-20 to 2026-12-31: 29,502 tile
                  probes and 8 browser visits). A same-origin path with an
                  optional query (`/api/census?format=text`); refused on an
                  entry with `vHost.root` (the static root serves its own
                  index) and on layer "none" (no vHost answers it).
                '';
              };

              vHost.lanOnly = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = ''
                  Refuse every client outside loopback and the LAN with a 403,
                  before the request reaches the backend. For "plain" vHosts
                  only (asserted in caddy-config): a plain vHost has no auth
                  layer of its own, so without this it answers wherever port
                  443 is reachable, VPN clients included. The backend's own
                  authentication stays what it is.
                '';
              };

              checks = lib.mkOption {
                type = lib.types.listOf (
                  lib.types.submodule {
                    options = {
                      name = lib.mkOption {
                        type = lib.types.str;
                        description = "Gatus endpoint name";
                      };
                      group = lib.mkOption {
                        type = lib.types.str;
                        default = "Infrastructure";
                        description = "Gatus endpoint group";
                      };
                      path = lib.mkOption {
                        type = lib.types.str;
                        default = "/health";
                        description = "Path appended to the loopback URL when `url` is null";
                      };
                      url = lib.mkOption {
                        type = lib.types.nullOr lib.types.str;
                        default = null;
                        description = ''
                          Absolute URL override (tcp://…, https://…, other
                          hosts). Defaults to
                          http://127.0.0.1:<entry.port><path>.
                        '';
                      };
                      interval = lib.mkOption {
                        type = lib.types.str;
                        default = "30s";
                        description = "Check interval (gatus duration)";
                      };
                      conditions = lib.mkOption {
                        type = lib.types.listOf lib.types.str;
                        default = [ "[STATUS] == 200" ];
                        description = ''
                          Gatus conditions. Follow the docs/agents/monitoring.md pat()
                          escape rules — `nix fmt`-surviving single-backslash
                          newlines, no ?/+ wildcards, anchored metric forms.
                        '';
                      };
                      alert = lib.mkOption {
                        type = lib.types.nullOr lib.types.str;
                        default = null;
                        description = ''
                          Discord alert description. null = auto-generated
                          ("<name> down — <sub>.<domain> unreachable");
                          "" = deliberately silent check.
                        '';
                      };
                      knownRed = lib.mkOption {
                        type = lib.types.nullOr lib.types.str;
                        default = null;
                        description = ''
                          Why this check is expected to read RED until something
                          outside the tree changes (an owner decision, an
                          upstream fix), in one clause without a trailing
                          period; null = a red check is a fault.

                          A known-red check is self-documenting by construction:
                          its Gatus name gains " (KNOWN-RED: <knownRed>)", it
                          carries the gatus tag "known-red" (the UI's tag
                          filter hides every such check in one click), and it
                          does not page: a permanently red check would burn
                          Discord failure events around the clock (the
                          KNOWN-RED doctrine of gatus-config.nix). It stays
                          visible on the Gatus and PapDashboard boards, and
                          `alert` must stay null or "" (the registry refuses
                          both together). The day such a check first reads
                          green its reason is stale: drop `knownRed` then, or
                          drop the check.
                        '';
                      };
                      alertFailureThreshold = lib.mkOption {
                        type = lib.types.nullOr (lib.types.ints.between 1 100);
                        default = null;
                        description = ''
                          '
                                                    Failed checks in a row before the alert pages (gatus
                                                    `failure-threshold` on the alert entry); null = the
                                                    provider default (3). A check whose fault a deploy
                                                    reproduces for a few minutes (the unit it probes is
                                                    stopped and started by the switch) sizes this past
                                                    that restart gap.
                        '';
                      };
                      client = lib.mkOption {
                        type = lib.types.attrs;
                        default = { };
                        description = "Gatus client settings (e.g. timeout)";
                      };
                      headers = lib.mkOption {
                        type = lib.types.attrs;
                        default = { };
                        description = "Extra request headers (e.g. auth)";
                      };
                      method = lib.mkOption {
                        type = lib.types.nullOr lib.types.str;
                        default = null;
                        description = "HTTP method for the probe (e.g. POST); null leaves gatus's GET default";
                      };
                      body = lib.mkOption {
                        type = lib.types.nullOr lib.types.str;
                        default = null;
                        description = "Request body for the probe (POST/write checks that must prove functional work, not just liveness); null sends none";
                      };
                    };
                  }
                );
                default = [ ];
                description = "Gatus health/liveness checks for this service";
              };

              homepage = lib.mkOption {
                type = lib.types.nullOr (
                  lib.types.submodule {
                    options = {
                      name = lib.mkOption {
                        type = lib.types.nullOr lib.types.str;
                        default = null;
                        description = ''
                          Tile label; null derives from the entry's subdomain
                          (or the entry name for headless tiles).
                        '';
                      };
                      group = lib.mkOption {
                        type = lib.types.nullOr lib.types.str;
                        default = null;
                        description = ''
                          Dashboard tab (existing name appends, new name opens
                          a tab); null lands in the default "Services" group.
                        '';
                      };
                      href = lib.mkOption {
                        type = lib.types.nullOr lib.types.str;
                        default = null;
                        description = "Link target; null derives https://<subdomain>.<domain>";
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
                          Tile logo: a dashboard-icons pack file name
                          (e.g. "miniflux.png"; served at /icons/ by
                          PapDashboard from the pack the module renders) or
                          an absolute http(s) image URL. Null renders the
                          monogram fallback and WARNS at eval (owner
                          directive 2026-10-25) — the §16 pre-deploy gate
                          still blocks monogram tiles at deploy time; names
                          are verified against the pack at build time
                          (modules/nixos/services/papdashboard.nix).
                        '';
                      };
                      iconFile = lib.mkOption {
                        type = lib.types.nullOr lib.types.path;
                        default = null;
                        description = ''
                          Custom icon file for THIS service's tile, copied
                          into the PapDashboard icon pack under the `icon`
                          name (extraIcons in papdashboard.nix — overrides a
                          same-named pack glyph). Use for a service's own
                          brand mark instead of a borrowed dashboard-icons
                          glyph; must be set together with a matching `icon`
                          file name (asserted at eval). Typically the
                          upstream flake's brand-asset passthru, e.g.
                          "''${cfg.package.brandAssets}/timesheets.svg", so
                          the logo provably rides the same rev as the
                          deployed binary. The registry copies it into the
                          icon pack for you (since 2026-11-26; before that
                          this option was documented but consumed nowhere
                          and every module wired services.papdashboard.extraIcons
                          by hand).
                        '';
                      };
                      checkUrl = lib.mkOption {
                        type = lib.types.nullOr lib.types.str;
                        default = null;
                        description = ''
                          Probe URL for metrics-only tiles without a probeable
                          href (e.g. a loopback /metrics or /api/tags endpoint).
                        '';
                      };
                    };
                  }
                );
                default = null;
                description = "Dashboard tile (historical name; consumed by the PapDashboard services tab)";
              };

              backup = lib.mkOption {
                type = lib.types.nullOr (
                  lib.types.submodule {
                    options = {
                      directory = lib.mkOption {
                        type = lib.types.str;
                        description = "Directory containing backup files";
                      };
                      filePattern = lib.mkOption {
                        type = lib.types.nullOr lib.types.str;
                        default = null;
                        description = "Glob pattern for backup files (default: *)";
                      };
                      maxAgeHours = lib.mkOption {
                        type = lib.types.int;
                        default = 25;
                        description = "Maximum age before the backup alerts as stale";
                      };
                    };
                  }
                );
                default = null;
                description = "backup-coordination freshness entry (the service still owns its backup unit/timer)";
              };

              monitored = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Register the unit in system-health monitoredServices (state/restart/crash-loop metrics)";
              };

              noDashboardTile = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = ''
                  Opt OUT of the dashboard-tile coverage assertion for a
                  web-facing (subdomain-bearing) entry that deliberately
                  carries no homepage tile. MUST carry a justification
                  comment where set — the default is: every web-facing
                  service is reachable from the Services tab.
                  Contradictory with a homepage tile: the flag is only
                  consulted for tile-less entries, so an entry carrying
                  both fails eval (see the assertions below).
                '';
              };

              otel = lib.mkOption {
                type = lib.types.nullOr (
                  lib.types.submodule {
                    options = {
                      serviceName = lib.mkOption {
                        type = lib.types.str;
                        description = "resource.service.name the binary reports to SigNoz";
                      };
                      shape = lib.mkOption {
                        type = lib.types.enum [
                          "grpc-url"
                          "http-url"
                          "http-host-port"
                        ];
                        description = ''
                          OTLP endpoint contract (must match the binary's
                          SDK — see otel-endpoint-audit): "http-host-port" =
                          Go otlptracehttp (host:4318, NO scheme);
                          "http-url" = Python/Node/Docker SDKs
                          (http://host:4318); "grpc-url" = Go otlptracegrpc /
                          Rust tonic (http://host:4317).
                        '';
                      };
                      maxAgeHours = lib.mkOption {
                        type = lib.types.int;
                        default = 26;
                        description = "Span freshness budget (event-driven services: 720)";
                      };
                    };
                  }
                );
                default = null;
                description = "OTLP tracing wiring: sets OTEL_EXPORTER_OTLP_ENDPOINT on the unit and registers it in signoz-coverage + otel-endpoint-audit";
              };

              oidc = lib.mkOption {
                type = lib.types.nullOr serviceTypes.oidcClientType;
                default = null;
                description = ''
                  Pocket ID OIDC client registration (native OIDC / Layer 1
                  services). The callback URLs MUST match the consumer's
                  redirect configuration byte-for-byte.
                '';
              };
            };
          })
        );
        default = { };
        description = "Service-integration registry: one entry per service, fanned out to Caddy/Gatus/Homepage/backup/monitoring/OTel/OIDC";
      };

      # Guard shape (both halves load-bearing, proven by probe):
      #   - `options ?` reads only DECLARATIONS, never values — a condition
      #     reading an option VALUE here (e.g. `<ns>.enable or false`)
      #     infinite-recurses through the very option being merged.
      #   - top-level `optionalAttrs` (NOT leaf-level mkIf) — a mkIf-wrapped
      #     definition of an UNDECLARED option is still collected and fails
      #     "option does not exist" on hosts importing a module subset.
      #   - branches combine via mkMerge, NEVER `//` — every branch carries
      #     the top-level `services` key, and `//` is SHALLOW: a chain keeps
      #     only the LAST branch's services subtree, silently dropping every
      #     earlier fan-out (the serviceConfig = X // Y class at module-config
      #     level; caught live 2026-09-14 when only the pocket-id branch fired).
      config = lib.mkMerge [
        {
          assertions =
            let
              dnsMissing = e: e.enable && e.subdomain != null && !builtins.elem e.subdomain dnsLocalSubdomains;
              # XOR, not OR: port AND root both set would silently serve the
              # static root (caddy's renderVHost checks root first) and lose
              # the proxy target; neither set has nothing to serve.
              vhostIncomplete =
                e:
                e.enable
                && e.vHost.layer != "none"
                && (e.subdomain == null || ((e.port == null) == (e.vHost.root == null)));
              checkWithoutPort = e: e.enable && builtins.any (c: c.url == null) e.checks && e.port == null;
              # tcp:// probes never see an HTTP status, so the [STATUS] == 200
              # conditions default evaluates false on EVERY result — the check
              # sits at 100% failure forever while the port is perfectly
              # healthy (2026-11-15 Immich ML class: the media-atlas Immich ML
              # dependency check was 0/100 across its whole life). A tcp check
              # must carry the [CONNECTED] condition explicitly (Mail Relay
              # pattern).
              tcpCheckMissingConnected =
                e:
                e.enable
                && builtins.any (
                  c:
                  c.url != null && lib.hasPrefix "tcp://" c.url && !builtins.elem "[CONNECTED] == true" c.conditions
                ) e.checks;
              # Forward-auth doctrine (docs/agents/forward-auth.md): one auth
              # layer per subdomain. An entry that registers a Pocket ID
              # client signs users in itself; a `protected` vHost puts
              # oauth2-proxy in front of that login, so every external client
              # passes two gates (owner ruling 2026-12-10: never).
              oidcBehindForwardAuth = e: e.enable && e.oidc != null && e.vHost.layer == "protected";
              # A known-red check never pages, so an alert text on it would
              # reach nobody: the reason belongs in knownRed.
              knownRedWithAlert =
                e: e.enable && builtins.any (c: c.knownRed != null && c.alert != null && c.alert != "") e.checks;
              # vHost.rootRedirect names a page the entry's own vHost serves, so
              # it is a same-origin path: the slash, more than the slash alone,
              # and none of the characters that end a Caddyfile token, open a
              # placeholder or leave the line. It also needs a vHost that
              # proxies: the root redirect would read as set on a layer "none"
              # entry (no vHost) and shadow the index of a static root.
              rootRedirectSameOrigin =
                target:
                lib.hasPrefix "/" target
                && builtins.substring 1 (lib.stringLength target - 1) target != ""
                && !builtins.any (c: builtins.elem c (lib.stringToCharacters target)) [
                  "\""
                  "'"
                  "{"
                  "}"
                  "\\"
                  " "
                  "\t"
                  "\n"
                ];
              rootRedirectMisplaced =
                e:
                e.enable
                && e.vHost.rootRedirect != null
                && (
                  e.vHost.layer == "none"
                  || e.subdomain == null
                  || e.vHost.root != null
                  || !(rootRedirectSameOrigin e.vHost.rootRedirect)
                );
            in
            [
              {
                assertion = lib.all (e: !dnsMissing e) (builtins.attrValues cfg);
                message = "integration: subdomain(s) missing from platforms/common/dns-local.nix (the cross-host DNS truth served by dnsblockd AND rpi3-dns): ${
                  lib.concatStringsSep ", " (
                    map (e: e.subdomain) (builtins.filter dnsMissing (builtins.attrValues cfg))
                  )
                }";
              }
              {
                assertion = lib.all (e: !vhostIncomplete e) (builtins.attrValues cfg);
                message = "integration: vHost layer != none requires subdomain + EXACTLY ONE of port / vHost.root: ${
                  lib.concatStringsSep ", " (lib.attrNames (lib.filterAttrs (_: vhostIncomplete) cfg))
                }";
              }
              {
                assertion = lib.all (e: !checkWithoutPort e) (builtins.attrValues cfg);
                message = "integration: relative-path checks need the entry's port: ${
                  lib.concatStringsSep ", " (lib.attrNames (lib.filterAttrs (_: checkWithoutPort) cfg))
                }";
              }
              {
                assertion = lib.all (e: !tcpCheckMissingConnected e) (builtins.attrValues cfg);
                message = "integration: tcp:// checks must carry explicit [CONNECTED] == true conditions — the [STATUS] == 200 default can never pass on a TCP probe (no HTTP status exists; chronic red that masks real outages — the 2026-11-15 Immich ML class). Give the check `conditions = [ \"[CONNECTED] == true\" ];` (Mail Relay pattern): ${
                  lib.concatStringsSep ", " (lib.attrNames (lib.filterAttrs (_: tcpCheckMissingConnected) cfg))
                }";
              }
              {
                assertion = lib.all (e: !oidcBehindForwardAuth e) (builtins.attrValues cfg);
                message = "integration: entries register a native OIDC client (oidc) behind vHost.layer = \"protected\" — oauth2-proxy forward-auth in front of the app's own Pocket ID login is a second auth layer on one subdomain. Set vHost.layer = \"plain\" (docs/agents/forward-auth.md): ${
                  lib.concatStringsSep ", " (lib.attrNames (lib.filterAttrs (_: oidcBehindForwardAuth) cfg))
                }";
              }
              {
                assertion = lib.all (e: !knownRedWithAlert e) (builtins.attrValues cfg);
                message = "integration: a known-red check does not page, so it declares no alert text; put the reason in knownRed: ${
                  lib.concatStringsSep ", " (lib.attrNames (lib.filterAttrs (_: knownRedWithAlert) cfg))
                }";
              }
              {
                assertion = lib.all (e: !rootRedirectMisplaced e) (builtins.attrValues cfg);
                message = "integration: vHost.rootRedirect must be a same-origin path on a proxied vHost — it starts with / and is more than / alone, carries no quote, brace, backslash or whitespace, and sits on no entry with vHost.root or vHost.layer = \"none\". Point it at a page the entry's own backend serves (\"/api/census?format=text\") or drop it: ${
                  lib.concatStringsSep ", " (lib.attrNames (lib.filterAttrs (_: rootRedirectMisplaced) cfg))
                }";
              }
            ];

          systemd.services = lib.mapAttrs' (
            name: e:
            lib.nameValuePair (unitOf name e) {
              environment.OTEL_EXPORTER_OTLP_ENDPOINT = otelEndpoint e.otel.shape;
            }
          ) otelEntries;
        }
        # Dashboard-tile coverage (2026-10-25): "every web-facing service on
        # the dashboard" — ENFORCED instead of remembered, same doctrine as
        # gatus-coverage-audit. Only on hosts that load the papdashboard
        # module (the fan-out guard pattern): a host without the dashboard
        # has no tile surface to cover. The 2026-09 homepage→PapDashboard
        # merge silently DROPPED forgejo's tile this way (its stale comment
        # claimed the tile "stays static in homepage.nix" — a file that no
        # longer existed); paperless's comment claimed "layer none keeps DNS
        # + tile derivation" while no homepage field existed. Assertions
        # close the class: a subdomain'd entry without a tile fails eval.
        (lib.optionalAttrs (options ? services.papdashboard) {
          assertions = [
            {
              assertion = missingTiles == { };
              message = ''
                integration: web-facing (subdomain-bearing) entries without a dashboard tile:
                ${lib.concatStringsSep "\n" (
                  lib.mapAttrsToList (
                    name: e:
                    "  ${name} (subdomain ${e.subdomain}) — https://${e.subdomain}.${domain} reachable but not on the Services tab"
                  ) missingTiles
                )}
                Every web-facing service MUST be reachable from the dashboard.
                Fix: give the entry a homepage tile (name/group/href are all
                optional — a minimal tile is `homepage = { icon = ...; }`), or
                — for a genuinely tile-less web service — set
                `noDashboardTile = true;` on the entry with a justification
                comment.
              '';
            }
            {
              assertion = contradictoryOptOuts == { };
              message = ''
                integration: entries set noDashboardTile = true AND a homepage tile (the flag is ignored while a tile exists):
                ${lib.concatStringsSep "\n" (lib.mapAttrsToList (name: _: "  ${name}") contradictoryOptOuts)}
                The opt-out only means anything on a tile-less entry. Remove one
                of the two: keep the tile (delete noDashboardTile) or keep the
                opt-out (delete the homepage block).
              '';
            }
            {
              assertion = danglingIconFiles == { };
              message = ''
                integration: entries set homepage.iconFile without a pack-style homepage.icon:
                ${lib.concatStringsSep "\n" (lib.mapAttrsToList (name: _: "  ${name}") danglingIconFiles)}
                The file is copied into the dashboard's icon pack under the tile's icon
                name, so it needs one: set icon = "<name>.svg" on the same homepage block
                (not null and not an http(s) URL), or drop iconFile.
              '';
            }
            {
              assertion = collidingIconFiles == { };
              message = ''
                integration: entries share an icon name while shipping different iconFile marks:
                ${lib.concatStringsSep "\n" (
                  lib.mapAttrsToList (name: e: "  ${name} (icon ${e.homepage.icon})") collidingIconFiles
                )}
                One icon-pack name can hold one file, so all but one of these tiles would
                show a foreign mark. Give each entry its own icon name.
              '';
            }
          ];

          # Icon-less registry tiles WARN (owner directive 2026-10-25: a
          # cosmetic gap must not fail the build) — the tile renders its
          # monogram fallback; the §16 pre-deploy inventory gate and the
          # icons_ok Gatus check remain the hard blocks at deploy time.
          warnings = lib.optionals (iconlessTiles != { }) [
            ''
              integration: registry tile(s) without an icon (rendering monogram fallback):
              ${lib.concatStringsSep ", " (lib.attrNames iconlessTiles)}
              Pick a dashboard-icons pack file name (e.g. "miniflux.png") or an
              http(s) image URL — the §16 pre-deploy gate blocks monogram tiles
              at deploy time.
            ''
          ];
        })
        (lib.optionalAttrs (options ? services.caddy-config) {
          # Keyed by SUBDOMAIN (caddy renders <key>.<domain>) — duplicate
          # subdomains across entries collide loudly here by design.
          services.caddy-config.extraVHosts = lib.mapAttrs' (
            _: e:
            lib.nameValuePair e.subdomain {
              inherit (e) port;
              inherit (e.vHost)
                layer
                root
                hostOverride
                frameAncestors
                probePaths
                lanOnly
                rootRedirect
                ;
            }
          ) vhostEntries;
        })
        (lib.optionalAttrs (options ? services.gatus-config) {
          services.gatus-config.extraEndpoints = map (
            {
              name,
              e,
              check,
            }:
            mkHttpCheck {
              inherit (check)
                group
                interval
                conditions
                ;
              name = checkName check;
              url = checkUrl name e check;
              alerts = checkAlert name e check;
            }
            // lib.optionalAttrs (isKnownRed check) { tags = [ "known-red" ]; }
            // lib.optionalAttrs (check.client != { }) { inherit (check) client; }
            // lib.optionalAttrs (check.headers != { }) { inherit (check) headers; }
            // lib.optionalAttrs (check.method != null) { inherit (check) method; }
            // lib.optionalAttrs (check.body != null) { inherit (check) body; }
          ) entryChecks;
        })
        (lib.optionalAttrs (options ? services.papdashboard) {
          services.papdashboard.extraTiles = lib.mapAttrsToList dashboardTile (
            lib.filterAttrs (_: e: e.homepage != null) enabledEntries
          );
          # homepage.iconFile lands in the icon pack under the tile's own
          # icon name (the option's documented contract, wired 2026-11-26).
          # Only pack-named marks: a null or URL icon has no pack slot, and
          # forcing one here would abort eval before the assertions print.
          services.papdashboard.extraIcons = lib.listToAttrs (
            map (e: lib.nameValuePair e.homepage.icon e.homepage.iconFile) (lib.attrValues packNamedIconFiles)
          );
        })
        (lib.optionalAttrs (options ? services.backup-coordination) {
          services.backup-coordination.backups = lib.mapAttrs (_: e: e.backup) backupEntries;
        })
        (lib.optionalAttrs (options ? services.system-health) {
          services.system-health.extraMonitoredServices = lib.mapAttrsToList unitOf monitoredEntries;
        })
        # Registry keys are UNIT names (the signoz-coverage reverse assertion
        # maps units that set the OTLP env var to expected keys), not entry
        # names — honor the unit override.
        (lib.optionalAttrs (options ? services.signoz-coverage) {
          services.signoz-coverage.expected = lib.mapAttrs' (
            name: e:
            lib.nameValuePair (unitOf name e) {
              serviceName = e.otel.serviceName;
              wiring = "env";
              maxAgeHours = e.otel.maxAgeHours;
            }
          ) otelEntries;
        })
        (lib.optionalAttrs (options ? services.otel-endpoint-audit) {
          services.otel-endpoint-audit.expectations = lib.mapAttrs' (
            name: e: lib.nameValuePair (unitOf name e) e.otel.shape
          ) otelEntries;
        })
        (lib.optionalAttrs (options ? services.pocket-id-config) {
          services.pocket-id-config.provision.extraOidcClients = lib.mapAttrsToList (
            _: e: e.oidc
          ) oidcEntries;
        })
      ];
    };
}
