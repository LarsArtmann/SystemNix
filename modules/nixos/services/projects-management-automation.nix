# Runbook: docs/services/projects-management-automation.md
# Projects Management Automation — thin wiring into SystemNix
# The actual NixOS module lives in the PMA flake (nixosModules.default).
# This file passes SystemNix-specific config: sops secrets, primary user.
{ inputs, ... }: {
  flake.nixosModules.projects-management-automation =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.projects-management-automation;
      primaryUser = config.users.primaryUser;
      pmaModule = inputs.projects-management-automation.nixosModules.default;
      sopsEnvPath = config.sops.templates."pma-env".path;
      inherit (import ../../../lib/default.nix lib) ports ioTier;

      # PMA's discovery daemon starves when the cgroup hits MemoryHigh and
      # enters page-cache direct reclaim: the unix socket keeps accepting
      # connections but never answers (observed twice on 2026-08-14 — the
      # 21h Overview-503 outage and a blocked deploy were both this). The
      # process stays "active", so only active probing catches it. Two
      # failed probes 30s apart → restart. Root cause needs an upstream fix
      # (memory-bounded scan starving the daemon goroutine); this bounds the
      # outage to ~5 min instead of hours.
      pmaDaemonWatchdog = pkgs.writeShellApplication {
        name = "pma-daemon-watchdog";
        runtimeInputs = [
          pkgs.curl
          pkgs.systemd
        ];
        text = ''
          set -u
          sock=/run/project-discovery/daemon.sock
          probe() {
            curl -sf --max-time 5 --unix-socket "$sock" http://localhost/v1/health >/dev/null 2>&1
          }
          if probe; then exit 0; fi
          sleep 30
          if probe; then exit 0; fi
          echo "pma daemon unresponsive on $sock (2 probes 30s apart) — restarting projects-management-automation"
          systemctl restart projects-management-automation.service
        '';
      };
    in
    {
      imports = [ pmaModule ];

      config = lib.mkIf cfg.enable {
        services.projects-management-automation = {
          # vendorHash shim DROPPED (2026-10-09): the service surface rode
          # the same drift treadmill as lib/lars-packages.nix — upstream
          # 96fd9304 bakes the got hash Bvuf0KUY… directly (first-hand
          # keep-going enumeration, /tmp/toplevel-fix-20261009.log).
          # TEMPORARY vendorHash shim RE-ADDED (2026-10-15 fleet wave,
          # first-hand got-hash from the 02:46 nh enumeration at locked
          # rev 3149585c; class comment: lib/lars-packages.nix
          # flakePkgShim — same value as the lars-packages surface)
          # DROPPED AGAIN (2026-10-17 wave): upstream flake.nix:111 at tip
          # 849573de bakes the shim's own 5WOy3BHv… value — bit-neutral
          # override (lock == tip; lars-packages surface dropped in the
          # same pass). Re-add ONLY via nix-hash-fix evidence, never by hand.
          # RE-ADDED 2026-10-23 (lock float): first-hand keep-going probe got
          # sha256-NBQcjrwD… (specified U9F6gATv). The value was held in a
          # shared lib/vendor-shims.nix because the lars-packages surface
          # shimmed the same hash — the module needs its own override only
          # because it consumes the flake's own package attr, which never sees
          # the lars-packages one. One value, two consumers; that shared file
          # was DELETED 2026-10-25 when both consumers dropped their shims.
          # DROPPED AGAIN 2026-10-25: upstream at the locked rev bdd12a3 bakes
          # a vendorHash that builds green THROUGH OUR LOCK (first-hand probe
          # 2026-10-25, goModules FOD exit 0) — the 2026-10-23 NBQcjrwD… shim
          # was the only stale value. Upstream package used directly; re-add
          # ONLY via nix-hash-fix evidence, never by hand.
          # vendorHash shim RE-ADDED (2026-10-26 lock float, first-hand
          # keep-going, float-proof-20261026-161006.log): upstream's baked
          # xvAVnWua… at b13d2e21 staled one day after the 2026-10-25
          # green-through-our-lock probe; got fWJuASoh… (same value as the
          # lars-packages surface). Drop when upstream bakes the got hash;
          # re-add ONLY via nix-hash-fix evidence, never by hand.
          # RE-STALE 2026-10-28 blanket float: pma@fbd3b1a8 spec fWJuASoh,
          # got v9mUgqkE (float-proof-20261028-214409.log) — both surfaces
          # (this module + lib/lars-packages.nix) carry the same value.
          # RE-STALE 2026-10-29 23:15 keep-going after the 7-input lock
          # revert (pma back at afccaf96): spec v9mUgqkE, got uTanAcTC
          # (~/.cache/fixwave/keepgoing.log) — both surfaces updated.
          # RE-STALE 2026-11-02 04:12 lock float: at pma@fde1c413 spec
          # uTanAcTC, got tR/Y9ul (first-hand,
          # ~/.cache/lockfloat/float-proof-20261102-043225-lars.log) — both
          # surfaces (this module + lib/lars-packages.nix) updated.
          # RE-STALE 2026-11-03 21:48 lock float: at pma@4053b2ed spec
          # tR/Y9ul, got R0Vv8yx (first-hand,
          # ~/.cache/lockfloat/float-proof-20261103-214837.log) — both
          # surfaces updated.
          # RE-STALE 2026-11-06 lock float: PMA@f598fc9 spec R0Vv8yx, got
          # ErtiXt04 (float-proof-20261106-000533.log); both surfaces
          # updated in the same pass.
          # RE-STALE 2026-11-10 nixpkgs-pin revert wave: at pma@da285ff spec
          # 7BFFSpEx, got qs1NJm2K (first-hand keep-going,
          # ~/.cache/toplevel-build-20261110-h.log); both surfaces updated.
          # Drop when upstream bakes qs1NJm2K.
          # RE-STALE 2026-11-12 cache-eviction re-enumeration: at 5723954f
          # spec qs1NJm2K, got f8YgjTEG (cqrs-shim-toplevel-proof.log); both
          # surfaces updated. Drop when upstream bakes f8YgjTEG.
          # SHIM DROPPED 2026-11-12: drop condition met the SAME DAY — the
          # daemon float moved pma to b1c9f8bc, whose upstream flake
          # ALREADY BAKES the new got 7yqBeT02 (got==bake); the morning's
          # f8YgjTEG paste re-staled within hours. Both surfaces
          # un-shimmed in the same pass.
          # RE-ADDED 2026-11-18 FOD-storm wave (MODULE surface — twin of the
          # lars-packages re-add in 421a084ec; both surfaces must move
          # together per the twin-surface rule): the lock float to f5c69f88
          # staled upstream's baked hsRXenCu under our graph — spec hsRXenCu,
          # got bW3OHQ3D (first-hand keep-going,
          # ~/.cache/toplevel-fix-20261118/enumeration.log; value AGREES
          # with the sibling session's keepgoing-1118.log stamp). Drop when
          # upstream bakes the got hash; re-add ONLY via nix-hash-fix
          # evidence, never by hand.
          # RE-STALE 2026-11-19 00:12 fleet float: f5c69f88 → a1ef3663; spec
          # bW3OHQ3D, got +JUDdQKw (first-hand keep-going,
          # keepgoing-1119.log; twin of the lars-packages surface — both
          # move together).
          # RE-STALE 2026-11-24 nixpkgs-root float wave: spec +JUDdQKw, got
          # IPEw5b8P (first-hand keep-going,
          # ~/.cache/gtd-pipeline/toplevel-build4.log; twin surface in
          # lib/lars-packages.nix updated the same wave).
          # RE-STALE 2026-11-28 02:28 daemon lock float (ba3437f5b): pma
          # 52322091 → 71795cc9; spec IPEw5b8P, got X0q2Dlin (first-hand
          # pre-deploy §11, 2026-11-28_02-58-16.log and _03-47-10.log). NOT
          # drop-safe: got ≠ the upstream bake at 71795cc9 (flake.nix:121).
          # Twin surface in lib/lars-packages.nix moved in the same pass.
          # vendorHash shim DROPPED (2026-12-04 lock wave): upstream 8e19606
          # bakes the measured got BGV3VltJ… (flake.nix:121; first-hand
          # keep-going, got == bake,
          # ~/.cache/build-fix-20261203/proof-2.log:226-228). Twin surface
          # in lib/lars-packages.nix un-shimmed in the same pass. Re-add
          # ONLY via nix-hash-fix evidence, never by hand.
          # vendorHash shim RE-ADDED (2026-12-06/07 lock wave): the input
          # floated again and the FOD re-staled; the got hash is first-hand
          # from the keep-going toplevel enumeration (~/.cache/lc-deploy/build.log),
          # the same value as the lars-packages twin surface.
          # RE-PROBED (2026-12-12): the input floated to 369160da (which
          # brings go-atomic-write 6f61a703 past `WriteFuncWithPerm`, the
          # symbol the previous rev's vendored go-flightrecorder needed);
          # got hash first-hand on evo-x2. Twin surface moved in the same
          # pass.
          package =
            inputs.projects-management-automation.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs
              {
                vendorHash = "sha256-JknSBOcCeZXUImpffGi4+NfYlO9sxP1hb8QPiMhPcpQ=";
              };
          user = primaryUser;
          group = "users";
          home = "/home/${primaryUser}";
          environmentFile = sopsEnvPath;
          # FastFlowLM (NPU LLM) is the desired local provider. The OpenAI
          # chain (DefaultChainFromEnv) reads OPENAI_BASE_URL + OPENAI_MODEL
          # from its environment — support landed in go-commit v0.8.0, which
          # PMA's own flake.lock pins (7321133, since master 7aff6aa6).
          # OPENAI_TIMEOUT (go-commit, 2026-10-07): go-commit's HTTP client
          # defaulted to 30s — shorter than flm's 2-5 min cold load, so every
          # cold-load commit disconnected the client mid-prefill and tripped
          # the flm v1.0.2 heap-corruption SIGABRT (crash 2026-10-07 12:23).
          # 10m covers the socket bridge's own 480s deadline with margin.
          # Inert until PMA re-vendors a go-commit with the env knob.
          # NOTE (2026-08-27): PMA's flake input no longer follows our
          # nixpkgs/go-commit/go-nix-helpers — its vendorHash is validated
          # against its OWN lock (DiscordSync/bank-sync/qmd precedent);
          # following drifts the vendored module set and breaks the FOD.
          extraEnvironment = [
            "OPENAI_API_KEY=local"
            "OPENAI_BASE_URL=http://127.0.0.1:${toString ports.fastflowlm}/v1"
            "OPENAI_MODEL=qwen3.6-moe:35b-a3b"
            "OPENAI_TIMEOUT=10m"
          ];
          # Pre-commit build gate (upstream TODO J3, hold-not-discard
          # semantics): a Go tree that does not build/vet is HELD — the
          # commit lands on the next event after the tree is fixed. Kills
          # the red-at-HEAD class where a broken intermediate state is
          # snapshotted into master (emeet-pixyd TODO #176, enabled
          # 2026-10-31). The gate runs GOWORK=off with a writable GOCACHE
          # under HOME=/home/lars (unit env).
          requireCleanBuild = true;
          requireCleanVet = true;
        };

        # The gate's go binary comes from the module's `pkgs.go` PATH entry
        # (1.26.x at this lock) — repos whose go.mod requires a newer
        # toolchain (emeet-pixyd: >= 1.27.1) would fail the gate on the
        # toolchain, not the tree, freezing their auto-commits as held WARN
        # loops. mkBefore puts go_1_27 ahead of the module's entry so the
        # gate always measures the tree, never the toolchain.
        # gcc (2026-11-03): the unit PATH carried no C compiler, so the
        # gate's `go build ./...` failed EVERY CGO-containing tree with
        # `cgo: C compiler "gcc" not found` — 1148 false holds in 4h across
        # ~110 repos (first hit 2026-11-02 14:34), starving the commit queue
        # into fleet-wide backlog. gcc restores dev-shell parity: the gate
        # measures the tree, not the gate's environment.
        systemd.services.projects-management-automation.path = lib.mkBefore [
          pkgs.go_1_27
          pkgs.gcc
        ];

        # OTel traces → local SigNoz OTLP/HTTP collector. Uses raw OTel SDK
        # (no go-cqrs-lite). Noop tracer when unset (zero overhead).
        # PMA_COMMITTER_WORKERS=2: each worker drives a git subprocess + LLM
        # API call concurrently. 4 workers on 260 repos was enough to generate
        # sustained 91% CPU and 16G page-cache pressure (see crash-analysis
        # 2026-08-09). 2 workers halves the concurrent pressure while still
        # keeping commit latency acceptable for a background daemon.
        systemd.services.projects-management-automation.environment = {
          OTEL_EXPORTER_OTLP_ENDPOINT = lib.mkDefault "localhost:${toString ports.signoz-otlp-http}";
          PMA_COMMITTER_WORKERS = lib.mkDefault "2";
          # 8 discovery workers (default min(GOMAXPROCS,8)) fault page cache
          # fast enough to push the cgroup into MemoryHigh direct reclaim,
          # starving the daemon goroutine — socket hangs observed 3x on
          # 2026-08-14 (21h, 9min, 5min after restart). 2 workers spread the
          # same IO over time; discovery is a background cache, latency is OK.
          # Remove if PMA bounds scan memory per-worker upstream.
          PMA_DISCOVERY_WORKERS = lib.mkDefault "2";
        };

        # The upstream NixOS module sets Type=notify + WatchdogSec=30s (commit
        # 6cdf05e5 "enable systemd notify"), but the Go binary never calls
        # sd_notify(READY=1). Result: systemd waits the full TimeoutStartSec
        # (90s), times out, kills the service, Restart=on-failure cycles it
        # forever. Override to Type=exec so systemd considers it started once
        # execve succeeds. WatchdogSec is inert without READY=1, zeroed for
        # clarity. Remove this override once upstream adds sd_notify support.
        #
        # ── Death-loop prevention (2026-08-09 crash) ──
        # PMA's anonymous memory (actual heap) is only ~370 MB, but reading
        # 260+ git repos during discovery charges ~16 GB of page cache to the
        # cgroup. The upstream module set NO MemoryHigh, NO CPUQuota, and
        # MemoryMax=16G. Result: page cache filled to 16G → kernel reclaimed
        # pages → PMA immediately re-read them → thrash loop with 91% CPU.
        # The kernel never OOM-killed (page cache is reclaimable), so the
        # thrashing ran indefinitely until system-wide memory pressure hit
        # 95% → kernel freeze → hardware watchdog reset.
        #
        # Fix: layered cgroup containment.
        #   MemoryHigh=12G / MemoryMax=16G: the scan working set of 260+ repos
        #     grew beyond the original 6G ceiling (2026-08-14: memory pinned at
        #     6.2-6.4G in permanent direct reclaim on every restart, daemon
        #     goroutine starved — socket hung 3x in one day, watchdog flapped
        #     PMA every ~5 min). Pre-incident config ran scans fine under a 16G
        #     max, so 12G high gives the scan headroom while 16G max keeps the
        #     hard bound that prevents the 2026-08-09 system freeze (16G of
        #     110G RAM cannot exhaust the machine alone).
        #   ManagedOOMPreference=omit: exempts PMA from systemd-oomd's
        #     memory-pressure killer. Discovery of 260+ repos legitimately
        #     causes >50% pressure for >20s (oomd's DefaultMemoryPressureLimit
        #     and DefaultMemoryPressureDurationSec), which oomd interprets as a
        #     runaway process and kills. Discovery is a burst, not a leak — it
        #     settles to ~250 MB after the scan completes.
        #     NOTE: ManagedOOMMemoryPressure has NO "off" value — "auto" is the
        #     DEFAULT (oomd will kill), and "kill" makes it more aggressive.
        #     The correct exemption directive is ManagedOOMPreference = "omit".
        #   MemorySwapMax=0: PMA has only ~370 MB anon — swapping is
        #     counterproductive and risks swap-thrashing.
        #   CPUQuota=200%: caps PMA at 2 cores.
        # ~/projects writer (2026-10-28 projects-subvol plan D6): the daemon
        # commits every repo under ~/projects — fail loud when the Samsung
        # subvol mount is absent instead of shadow-writing the stale @ copy
        # beneath it. Conditional on the mount being declared (VM/test hosts
        # unaffected; clickhouse hasAttr pattern).
        systemd.services.projects-management-automation.unitConfig.RequiresMountsFor =
          lib.optionals (builtins.hasAttr "/home/lars/projects" config.fileSystems) [ "/home/lars/projects" ]
          # buildcache mount for the gate's Go caches (2026-12-05, see the
          # comment below): same mount-gated append. One definition only:
          # a second one is a duplicate-attribute error in Nix.
          ++ lib.optionals (builtins.hasAttr "/mnt/buildcache" config.fileSystems) [ "/mnt/buildcache" ];

        # Go caches for the build gate (2026-12-05): the gate (pma-daemon
        # buildgate.go runStep) runs `go build` + `go vet` with GOWORK=off and
        # the unit env, which carries no GO* vars, so Go used its defaults:
        # GOCACHE=$HOME/.cache/go-build. On this host that is a home-manager
        # symlink into /mnt/buildcache/go-build, and upstream's
        # ProtectSystem=strict left that mount read-only inside the sandbox:
        # 9213 gate runs since 2026-12-04 22:00 died with
        # `open /home/lars/.cache/go-build/<id>-d: read-only file system`
        # (journalctl -u projects-management-automation), every commit held.
        # Fix: the mount writable for the unit + the login shell's caches and
        # flags (printenv GO*: same four values), so the gate measures the
        # tree, not a read-only cache. With a writable cache the gate passes
        # in ~15s and the daemon commits right after. /mnt/buildcache rides
        # the RequiresMountsFor list above (appended there; a second
        # definition of the attribute would be a duplicate-definition error).
        # Gated on the MOUNT being declared, same hasAttr pattern as above:
        # a ReadWritePaths entry whose mount is absent aborts the unit's
        # namespace setup (226/NAMESPACE, see buildcache.nix "gate the MOUNT,
        # not the path").
        systemd.services.projects-management-automation.serviceConfig = lib.mkMerge [
          {
            Type = lib.mkForce "exec";
            WatchdogSec = lib.mkForce "0";
            # Ghost-socket root cause (2026-10-07 16:28 incident): upstream's
            # module still declares RuntimeDirectory=project-discovery on THIS
            # service, a leftover from the pre-2026-09-07 era when PMA hosted
            # the embedded discovery daemon. systemd removes a unit's
            # RuntimeDirectory on stop — PMA's deploy-stop flushed
            # /run/project-discovery/, unlinking the LIVE standalone daemon's
            # socket; PMA's restart then recreated the dir EMPTY. The daemon
            # process kept running yet was unreachable: overview crash-looped
            # ~26h on its (correct) daemon-gate. The socket dir has exactly ONE
            # owner now: project-discovery-daemon.service. PMA is a CLIENT —
            # clients connect, they never co-declare the directory
            # (systemd-shape-audit class 6 enforces this repo-wide).
            RuntimeDirectory = lib.mkForce [ ];
            MemoryMax = lib.mkForce "16G";
            MemoryHigh = lib.mkForce "12G";
            MemorySwapMax = lib.mkForce "0";
            CPUQuota = lib.mkForce "200%";
            ManagedOOMPreference = "omit";
            # The daemon commits across 260+ repos whose pre-commit hooks
            # require repo-specific toolchains (bash, nix, gitleaks,
            # golangci-lint, dprint, ...) that no service PATH can carry.
            # Its PATH (pma, git, coreutils, findutils, grep, sed, systemd)
            # lacks even bash, so every "#!/usr/bin/env bash" hook fails to
            # exec and each `git commit` exits 1 — the daemon then regenerates
            # commit messages via LLM and retries forever (live 2026-08-19,
            # PMA ce0f638). Env-config (GIT_CONFIG_*) beats repo and global
            # config files, so pointing core.hooksPath at an empty directory
            # disables repo hooks FOR THE DAEMON ONLY; interactive commits
            # keep full hooks. Secret-safety backstop: GitHub push protection
            # + secret-history-scan CI gate every push.
            # Root fix belongs upstream (PMA committer should skip hooks
            # explicitly); the identity entries are mkAfter so they win the
            # systemd Environment= later-wins ordering over upstream's raw,
            # space-broken "GIT_AUTHOR_NAME=Lars Artmann" items.
            Environment = lib.mkAfter [
              ''"GIT_AUTHOR_NAME=Lars Artmann"''
              ''"GIT_AUTHOR_EMAIL=git@lars.software"''
              ''"GIT_COMMITTER_NAME=Lars Artmann"''
              ''"GIT_COMMITTER_EMAIL=git@lars.software"''
              "GIT_CONFIG_COUNT=1"
              "GIT_CONFIG_KEY_0=core.hooksPath"
              "GIT_CONFIG_VALUE_0=/var/empty"
              # Health listener OFF the upstream-pinned 9190: that port sits
              # inside ocis's 9100-9304 internal band (opencloud thumbnails
              # binds 9190; 2026-10-27 band vacation). Upstream sets this var
              # in a raw Environment list — same later-wins mechanism as the
              # git identity entries above (the 2026-08-10 mkForce attempt
              # lost exactly this way; mkAfter lands physically LAST and
              # wins). Registry: lib/ports.nix pma-health = 9420.
              "PMA_HEALTH_LISTEN_ADDR=127.0.0.1:${toString ports.pma-health}"
            ];
          }
          {
            ReadWritePaths = lib.optionals (builtins.hasAttr "/mnt/buildcache" config.fileSystems) [
              "/mnt/buildcache"
            ];
            # mkAfter so these land after upstream's raw Environment list
            # (later wins, same mechanism as the entries above).
            Environment = lib.mkIf (builtins.hasAttr "/mnt/buildcache" config.fileSystems) (
              lib.mkAfter [
                "GOCACHE=/mnt/buildcache/go-build"
                "GOMODCACHE=/mnt/buildcache/go-mod"
                "GOEXPERIMENT=jsonv2"
                "GOPRIVATE=github.com/larsartmann/*,github.com/LarsArtmann/*"
              ]
            );
          }
          ioTier.build
        ];

        # Watchdog only makes sense while PMA HOSTS the daemon. Once the
        # standalone project-discovery-daemon service owns the socket
        # (enableDiscoveryDaemon = false), restarting PMA can never heal a
        # dead socket — the probe would restart PMA every 5 minutes for
        # nothing. The standalone unit carries its own WatchdogSec.
        systemd.services.pma-daemon-watchdog =
          lib.mkIf config.services.projects-management-automation.enableDiscoveryDaemon
            {
              description = "Restart PMA when its discovery daemon hangs (responsive-socket probe)";
              # Watchdog must not restart PMA into an absent projects mount
              # (plan D6): refuse while the subvol is down, same as the daemon.
              unitConfig.RequiresMountsFor =
                lib.optionals (builtins.hasAttr "/home/lars/projects" config.fileSystems)
                  [ "/home/lars/projects" ];
              serviceConfig = {
                Type = "oneshot";
                ExecStart = lib.getExe pmaDaemonWatchdog;
              };
            };

        systemd.timers.pma-daemon-watchdog =
          lib.mkIf config.services.projects-management-automation.enableDiscoveryDaemon
            {
              description = "Probe the PMA discovery daemon every 5 minutes";
              wantedBy = [ "timers.target" ];
              timerConfig = {
                OnBootSec = "5min";
                OnUnitActiveSec = "5min";
                AccuracySec = "1min";
              };
            };

        # The upstream module's raw PMA_HEALTH_LISTEN_ADDR=…:9190 line stays
        # in the unit TEXT (the mkAfter override above wins at runtime —
        # systemd later-Environment-wins; the 2026-10-27 ocis band vacation
        # moves the daemon to ports.pma-health = 9420). The stale 9190
        # literal is inert text: exempt, not registered — it names no live
        # listener (and 9190 is now inside ocis's internal band anyway).
        services.port-registry-audit.allowPorts = [ 9190 ];

        # Service-integration registry entry: the two health-endpoint checks
        # (daemon readiness + commit-backlog age) and system-health
        # monitoring of the daemon unit. Replaces rows in gatus-config.nix.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          projects-management-automation = {
            inherit (cfg) enable;
            vHost.layer = "none";
            monitored = true;
            checks = [
              {
                name = "PMA Daemon Health";
                group = "Monitoring";
                url = "http://127.0.0.1:${toString ports.pma-health}/readyz";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 500"
                ];
                alert = "PMA health endpoint reports not-ready — the auto-commit daemon or discovery daemon is failing. The process may be alive but non-functional. Check: journalctl -u projects-management-automation -n 50";
              }
              # Commit-backlog age: the check meant to catch a silently
              # degraded committer (process healthy, commits not landing).
              # The 2026-08-22..09-02 blackout ran 11 days with healthz
              # green because nothing watched change AGE. /backlog serves
              # {"max_age_seconds": N}; alert when the oldest uncommitted
              # change exceeds 24h.
              #
              # What a failure actually is (gatus 5.38.0, live-verified
              # 2026-12-05): a client timeout fails ONLY [STATUS] (0) == 200,
              # because the [BODY] condition passes on an empty body. And on
              # this host max_age_seconds is always 0: pma computes the
              # snapshot with `git status` on its configured watch path
              # (/home/lars/projects, not a repository), so until pma
              # computes it per repo this check can fail on transport or on
              # a 404 (binary predates /backlog) only. The 2026-12-04 20:53
              # and 22:13 alerts (resolved 21:48 and 22:28) were that: the
              # daemon was stalled (PMA Daemon Health red over the same
              # windows) and the old text claimed a 24h backlog. Upstream
              # fix row: docs/todo/upstream.md.
              #
              # client.timeout: gatus defaults to 10 s, and every poll pays
              # a cold snapshot (the daemon caches 5 min, this interval is
              # 5 min), which forks git. Pin 60 s so a storm-slowed answer
              # still completes; a daemon that cannot answer at all is the
              # PMA Daemon Health page.
              {
                name = "PMA Commit Backlog";
                group = "Monitoring";
                url = "http://127.0.0.1:${toString ports.pma-health}/backlog";
                interval = "5m";
                client.timeout = "60s";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY].max_age_seconds < 86400"
                ];
                alert = "PMA commit-backlog guard failed, NOT proof of a 24h backlog: /backlog unanswered (stalled daemon, PMA Daemon Health fires too; 404 = old binary) or the oldest uncommitted change hit 24h. Runbook: docs/services/projects-management-automation.md. Check: pma service backlog, journalctl -u projects-management-automation -n 50";
              }
            ];
          };
        };
      };
    };
}
