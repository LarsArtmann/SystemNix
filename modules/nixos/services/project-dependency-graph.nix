# project-dependency-graph: the service form of project-dependency-graph
# (github:LarsArtmann/project-dependency-graph) — `depgraph serve`, the
# webUI over the dependency graph of the owner's Go projects, live.
#
# What the binary is, read in its sources at af200b75 (the locked revision)
# and measured under a unit shaped like this one's (2027-01-02):
#   - `serve` listens on ":<port>", EVERY interface (serve.go:134); `--port`
#     is its one network flag. The kernel's address filter keeps the port to
#     loopback here: in a system unit it drops what arrives from any other
#     address. The filter costs the unit nothing: it calls no host, its
#     discovery is a Unix socket (proven in the unit's shape: the daemon
#     answered 0.19 s after the start under it).
#   - A bare `serve` is refused ("serve requires HTML format, got \"d2\""):
#     dispatchMode forces the format to html (main.go:173) after Validate
#     read it (config.go:377 validateServe). The unit passes --format html.
#   - At every start it hands http://localhost:<port> to the opener of the
#     platform (serve.go:148 openBrowserFunc, :298 xdg-open), before the
#     accept loop. The system's xdg-open answers status 3 here in half a
#     second (no display) and the journal reads "could not open browser" at
#     every start; a no-op xdg-open leads the unit's PATH instead.
#   - Four routes (serve.go): `/` the page (one HTML file with ECharts in
#     it: 6.9 MB for the 262 modules of this host, 1450 nodes and 18671
#     edges), `/events` the reload stream (SSE), `/badge.svg` the health
#     badge and `/health-trend.json` the scores of the builds so far.
#     Everything else is 404. There is no /healthz.
#   - The page is built on request and kept for 30 s (serve.go:33
#     graphCacheTTL, a constant no flag reaches; :71 drops it on age and on
#     a changed .mod file under --dir). One build is 10 s here with the
#     discovery daemon (the discovery answers from the daemon's cache in
#     0.2 s; 9.5 s go into the code statistics of the workspace members,
#     discovery/workspace.go:482 enrichWorkspaceCodeStats, a walk of every
#     Go file) and 20 s on a cold cache: a process peak of 175 MB (VmHWM),
#     12 s of CPU, 1.8 GB read, and up to 1.1 GB charged to the cgroup as
#     page cache. So every request for `/` or `/badge.svg` that is older
#     than the cache pays a build: the tile probe and the liveness check
#     read /health-trend.json, which builds nothing, and the functional
#     check reads the page four times an hour.
#   - It writes nothing (--output, --use-cache and --cache-dir are the
#     CLI's): no state, no backup. It reads the project checkouts under
#     --dir, read-only.
#   - Discovery goes through project-discovery-daemon.service when
#     PROJECT_DISCOVERY_MODE is daemon (discovery SDK v0.24.1: the mode is
#     probed at NewClient, and a daemon that is away later is probed again
#     at every failed call). The unit stays thin that way — the embedded
#     pipeline over this host's 262 modules is the daemon's own spike to
#     make — and fails its start while the daemon is away instead of
#     falling back to it.
#   - It has no sign-in. The page names every private repository of the
#     owner: its door is the vHost's, forward-auth outside the LAN.
{
  inputs,
  ...
}:
{
  flake.nixosModules.project-dependency-graph =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.project-dependency-graph;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ports
        ioTier
        ;
      unit = "project-dependency-graph";
      subdomain = "depgraph";
      publicHost = "${subdomain}.${config.networking.domain}";
      src = inputs.project-dependency-graph;
      bin = lib.getExe cfg.package;
      base = "http://127.0.0.1:${toString cfg.port}";
      trendUrl = "${base}/health-trend.json";
      daemonUnit = "project-discovery-daemon.service";
      useDaemon = cfg.discoveryMode == "daemon";
      daemonEnabled = (config.services.project-discovery-daemon.enable or false)
        && (config.systemd.services ? project-discovery-daemon);
      # The opener the server runs at every start (serve.go:148). A no-op
      # ahead on the unit's PATH: the system's own answers status 3 here (no
      # display) and puts "could not open browser" into the journal at every
      # start.
      xdgOpenNoop = pkgs.writeShellScriptBin "xdg-open" "exit 0";
      # Flags extraFlags may not carry: the ones the unit passes itself
      # (its shape is asserted on them), --timeout (a limit on discovery:
      # the serve would end with the first build that runs into it),
      # --output, --use-cache and --cache-dir (the CLI's writes; the unit
      # has nowhere to write), --html-cdn (the page would fetch ECharts from
      # a third party instead of its own file), and --repo-info and --render
      # (the gh and d2 CLIs, which are not on the unit's PATH).
      refusedFlags = [
        "--dir"
        "--port"
        "--format"
        "--log-format"
        "--timeout"
        "--output"
        "--use-cache"
        "--cache-dir"
        "--html-cdn"
        "--repo-info"
        "--render"
      ];
      unitPath = config.systemd.services.${unit}.path;
      svc = config.systemd.services.${unit}.serviceConfig;
      execText = " ${lib.concatStringsSep " " (lib.toList svc.ExecStart)} ";
      startContract = {
        Type = "exec";
        # active once the page answered once: one build is 10 s here and
        # 20 s on a cold discovery cache, and a request under a storm can
        # take a minute. Three attempts of 55 s stay inside the 180 s.
        TimeoutStartSec = "180s";
        ExecStartPost = "${lib.getExe pkgs.curl} -sf -o /dev/null --max-time 55 --retry 2 --retry-delay 2 --retry-all-errors ${base}/";
      };
    in
    {
      imports = [
        {
          services.catalog.${unit} = {
            inherit subdomain;
            port = ports.${unit};
            description = "Dependency graph webUI of the Go projects";
            healthPath = "/health-trend.json";
          };
        }
      ];
      options.services.${unit} = {
        enable = lib.mkEnableOption "project-dependency-graph, the dependency graph webUI (depgraph serve)";
        package = lib.mkOption {
          type = lib.types.package;
          # The vendorHash twin of lib/lars-packages.nix (flakePkgShim
          # inputs.project-dependency-graph): the derivation of the
          # `depgraph` on the PATH, from the same locked revision. Both
          # surfaces move in one pass;
          # tests/test-project-dependency-graph.nix holds them equal.
          default = src.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs {
            vendorHash = "sha256-KkyCFyHhppo5+W2FdvUVT6hMsVQJ+FSqVOYiRTGTrdU=";
          };
          description = "The project-dependency-graph package (depgraph).";
        };
        port = lib.mkOption {
          type = lib.types.port;
          default = ports.${unit};
          description = "Loopback port of the server (lib/ports.nix).";
        };
        dir = lib.mkOption {
          type = lib.types.str;
          default = "/home/${config.users.primaryUser}/projects";
          description = ''
            The directory of the project checkouts the graph is built from
            (--dir), read only. On evo-x2 the btrfs subvolume the discovery
            daemon indexes too, never its empty shadow.
          '';
        };
        user = lib.mkOption {
          type = lib.types.str;
          default = config.users.primaryUser;
          description = ''
            The user the server runs as: the owner of the checkouts and of
            the discovery daemon's socket. There is no DynamicUser here on
            purpose — the home is 0700 and the socket belongs to this user.
          '';
        };
        discoveryMode = lib.mkOption {
          type = lib.types.enum [
            "daemon"
            "standalone"
          ];
          default = "daemon";
          description = ''
            How the projects are discovered (PROJECT_DISCOVERY_MODE of the
            discovery SDK). "daemon": through project-discovery-daemon.service,
            whose socket the user of this unit reaches; the unit stays thin
            and fails its start while the daemon is away. "standalone": the
            pipeline inside this process, for a host without the daemon over
            a small directory (git then needs to be on the unit's PATH, and
            is).
          '';
        };
        extraFlags = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = ''
            More flags of `depgraph serve` after the ones the unit passes
            itself (--dir, --port, --format html, --no-mr, --log-format json),
            for what the page shows: --theme light, --exclude-third-party,
            --skip-dir … . Refused (asserted): the unit's own flags and the
            ones that break its shape — --timeout, --output, --use-cache,
            --cache-dir, --html-cdn, --repo-info, --render.
          '';
        };
      };
      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          (lib.optionalAttrs (options ? services.integration) {
            services.integration.${unit} = {
              enable = true;
              inherit subdomain unit;
              inherit (cfg) port;
              vHost.layer = "protected";
              checks = [
                {
                  # Builds nothing (the trend file is written by a build, not
                  # read for one): the cheap proof that the server answers
                  # and has built a graph in this incarnation — the start
                  # contract fetched the page once.
                  name = "${unit}";
                  group = "Development";
                  path = "/health-trend.json";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"score\"*)"
                  ];
                  alert = "${unit} down: ${publicHost} no longer answers its health trend. Check: systemctl status ${unit}, journalctl -u ${unit}";
                }
                {
                  # The page itself, as a browser gets it: the full build,
                  # the graph and its embedded ECharts. Each run pays one
                  # build when the cache is older than 30 s, so this runs
                  # four times an hour and not more.
                  name = "${unit} page";
                  group = "Development";
                  path = "/";
                  interval = "15m";
                  client = {
                    timeout = "60s";
                  };
                  alertFailureThreshold = 2;
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*id=\"layout-preset\"*)"
                    "[BODY] == pat(*echarts*)"
                  ];
                  alert = "${unit} page broken: GET / no longer answers the graph page. Check: journalctl -u ${unit}, and the discovery daemon (systemctl status project-discovery-daemon)";
                }
              ];
              homepage = {
                name = "Dependency Graph";
                group = "Development";
                description = "The dependencies of the Go projects, live";
                icon = "${unit}.svg";
                iconFile = ./project-dependency-graph.svg;
                # The dashboard probes every tile's address every 30 s: the
                # trend file, never the page (a probe of `/` would rebuild
                # the graph twice a minute for good).
                checkUrl = trendUrl;
              };
              monitored = true;
            };
          })
          {
            assertions = [
              {
                assertion = lib.toList svc.IPAddressAllow == [ "localhost" ] && lib.toList svc.IPAddressDeny == [ "any" ];
                message = "services.${unit}: the unit must keep IPAddressAllow=localhost with IPAddressDeny=any — the binary binds every interface (serve.go:134) and calls no host; the filter is what keeps the port to loopback, and the firewall rule of the older services is not rendered here.";
              }
              {
                assertion = lib.hasInfix " --format html " execText;
                message = "services.${unit}: ExecStart must pass --format html — without it the binary refuses to start (config.go:377 validateServe reads the format before main.go:173 forces it).";
              }
              {
                assertion = lib.hasInfix " --dir ${cfg.dir} " execText && lib.hasInfix " --port ${toString cfg.port} " execText;
                message = "services.${unit}: ExecStart must pass --dir ${cfg.dir} and --port ${toString cfg.port} — on its defaults the binary serves another directory on port 8080, outside the port registry.";
              }
              {
                assertion = !lib.hasInfix " --timeout" execText;
                message = "services.${unit}: ExecStart must not pass --timeout — a serve ends with the first build that runs into it.";
              }
              {
                assertion = lib.elem "HOME=/var/empty" (lib.toList svc.Environment);
                message = "services.${unit}: the unit must set HOME=/var/empty — the binary reads ~/.config/depgraph/config.json and ~/.mrconfig at its start, and a service follows the tree, not the owner's shell.";
              }
              {
                assertion = unitPath != [ ] && lib.head unitPath == xdgOpenNoop;
                message = "services.${unit}: a no-op xdg-open must lead the unit's path (systemd.services.<unit>.path) — the server opens a browser at every start (serve.go:148), and the system's xdg-open fails into the journal without one.";
              }
              {
                assertion = !useDaemon || daemonEnabled;
                message = "services.${unit}: discoveryMode \"daemon\" needs project-discovery-daemon.service on this host (services.project-discovery-daemon.enable) — its socket is the unit's only discovery path then, and the start fails without it. Enable the daemon, or set discoveryMode = \"standalone\".";
              }
              {
                assertion = lib.all (flag: !(lib.elem flag refusedFlags)) cfg.extraFlags;
                message = "services.${unit}: extraFlags may not carry a flag the unit passes itself nor one that breaks its shape (${lib.concatStringsSep ", " refusedFlags}).";
              }
              {
                assertion = lib.hasPrefix "/" cfg.dir;
                message = "services.${unit}: dir must be an absolute path (it is the server's working root).";
              }
              {
                assertion = !(svc ? StateDirectory);
                message = "services.${unit}: the server writes nothing — a StateDirectory would promise a state there is none of.";
              }
            ];
            systemd.services.${unit} =
              {
                description = "${unit}: the dependency graph webUI of the Go projects (depgraph serve)";
                wantedBy = [ "multi-user.target" ];
                startLimitBurst = 5;
                startLimitIntervalSec = 300;
                inherit onFailure;
                restartTriggers = [ cfg.package ];
                # The no-op opener leads; git follows only where the process
                # discovers by itself (the embedded pipeline's git enricher
                # finds it on the PATH).
                path = [ xdgOpenNoop ] ++ lib.optionals (!useDaemon) [ pkgs.git ];
                # The checkouts are read off their own subvolume where one
                # is declared: never off the empty shadow of an unmounted
                # mount point.
                unitConfig.RequiresMountsFor = lib.optionals (config.fileSystems ? ${cfg.dir}) [ cfg.dir ];
              }
              // lib.optionalAttrs useDaemon {
                # The daemon's socket is the discovery path: start behind it,
                # and stop and start with it (a restarted daemon may speak a
                # new protocol; a stopped one leaves this unit nothing to ask).
                after = [ daemonUnit ];
                wants = [ daemonUnit ];
                partOf = [ daemonUnit ];
              }
              // {
                serviceConfig = lib.mkMerge [
                  {
                    ExecStart = lib.escapeShellArgs (
                      [
                        bin
                        "serve"
                        "--dir"
                        cfg.dir
                        "--port"
                        (toString cfg.port)
                        "--format"
                        "html"
                        "--no-mr"
                        "--log-format"
                        "json"
                      ]
                      ++ cfg.extraFlags
                    );
                    # The CLI's own files stay out: no config file of a
                    # home, no working directory that is one.
                    Environment = [
                      "HOME=/var/empty"
                      "PROJECT_DISCOVERY_MODE=${cfg.discoveryMode}"
                    ];
                    WorkingDirectory = "/var/empty";
                    User = cfg.user;
                    Group = config.users.users.${cfg.user}.group;
                    IPAddressAllow = "localhost";
                    IPAddressDeny = "any";
                  }
                  startContract
                  (harden {
                    # The process holds under 200 MB; the budget is for the
                    # page cache of a build (1.8 GB read, 1.1 GB charged on a
                    # cold run), which the kernel reclaims under pressure —
                    # a cap below the read set would make every build evict
                    # its own cache.
                    MemoryMax = "4G";
                    ProtectHome = "read-only";
                    ProtectSystem = "strict";
                  })
                  (serviceDefaults { })
                  ioTier.service
                ];
              };
          }
        ]
      );
    };
}
