# House-layer wiring test for the tq-agent-pool module (pure eval, no VM).
#
# The UPSTREAM module (deploy/nixos/tq-agent-pool.nix) has its own
# checks.module-eval in the go-taskqueue flake covering option rendering and
# drain invariants. THIS test pins the SystemNix overlay: primary-user pool,
# pool journal on the HDD pool, sops EnvironmentFile bridge, the storage-dir
# mount gate, bootstrap shape, CLI on PATH, and the enable gate.
#
# Pure-eval class (sops-key-audit pattern): assertions are forced when the
# flake evaluates this check, so `nix flake check --no-build` runs them — and
# the output derivation embeds ONLY booleans/names, never unit strings with
# package store-path context, so building the check never builds the Go
# package. The fake package (writeShellScriptBin "tq") satisfies
# lib.getExe' … "tq" shape cheaply.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;
  house = ((import ../modules/nixos/services/tq-agent-pool.nix) { }).flake.nixosModules.tq-agent-pool;
  inherit ((import ../lib/default.nix lib)) ports;

  fakeTq = pkgs.writeShellScriptBin "tq" "exit 0";
  # The house module wraps the input package in overrideAttrs (git-in-sandbox
  # fix, 2026-10-02), so identity equality against fakeTq can never hold —
  # assertions must tolerate one wrapper layer around the input package.
  fakeTqName = fakeTq.name;

  eval =
    enableFlag:
    (inputs.nixpkgs.lib.nixosSystem {
      inherit system;
      specialArgs.inputs.go-taskqueue = {
        # House module pulls the package from inputs — fake keeps this eval
        # hermetic while the REAL upstream module provides the option set.
        packages.${system}.default = fakeTq;
        nixosModules.default = inputs.go-taskqueue.nixosModules.default;
      };
      modules = [
        inputs.sops-nix.nixosModules.sops
        inputs.go-taskqueue.nixosModules.default
        house
        # co-import: the module declares a services.integration entry (mkIf-wrapped options?-guard caveat, 2026-09-15)
        (import ../modules/nixos/services/integration.nix { }).flake.nixosModules.integration
        # House sops.nix declares the real template under svcEnabled
        # "tq-agent-pool" (evo-x2 scope); minimal stand-in so the module's
        # EnvironmentFile reference evaluates in this bare eval.
        { sops.templates."tq-agent-pool-env" = { }; }
        # The house pool unit embeds pkgs.maintenance-entry-gate in its
        # admission wrapper (overlays/shared.nix provides the gate in the
        # REAL host eval); stand in a stub so the pool-entry-gate legs can
        # assert the wiring without dragging the whole shared overlay into
        # this hermetic harness.
        {
          nixpkgs.overlays = [
            (_final: prev: {
              maintenance-entry-gate = prev.writeShellScriptBin "maintenance-entry-gate" "exit 0";
            })
          ];
        }
        { services.tq-agent-pool.enable = enableFlag; }
        { system.stateVersion = "26.11"; }
      ];
    }).config;

  on = eval true;
  off = eval false;

  pool = on.systemd.services.tq-agent-pool;
  serve = on.systemd.services.tq-serve;
  storage = on.systemd.services.tq-storage-dir;
  bootstrap = on.systemd.services.tq-bootstrap;

  firstToken = str: builtins.head (lib.splitString " " str);

  # ExecStart may be a list (oneshot allows multiple commands — the
  # 2026-11-24 bootstrap model split made it two invocations).
  execStartText =
    unit:
    if builtins.isList unit.serviceConfig.ExecStart then
      builtins.concatStringsSep "\n" unit.serviceConfig.ExecStart
    else
      unit.serviceConfig.ExecStart;

  cases = [
    {
      name = "pool-binary-is-package-bin-tq";
      pass = lib.hasSuffix "/bin/tq" (firstToken pool.serviceConfig.ExecStart);
    }
    {
      name = "pool-envfile-is-dedicated-sops-template";
      pass = pool.serviceConfig.EnvironmentFile == [ on.sops.templates."tq-agent-pool-env".path ];
    }
    {
      # Verify gate + agent go commands inherit the pool env, NOT the fish
      # session: without jsonv2 every Go task on a jsonv2 repo dead-letters
      # (tq facts 2903/2987/2996-3001).
      name = "pool-carries-goexperiment-jsonv2";
      pass = builtins.elem "GOEXPERIMENT=jsonv2" (pool.serviceConfig.Environment or [ ]);
    }
    {
      # The gate in a scope of its own (2026-12-21): the pool's own bound
      # must never hold the verify gate, and the wrapped probe rides the
      # same line.
      name = "pool-gate-runs-in-its-own-scope";
      pass =
        builtins.match ".* --verify-wrapper '?[^ ]*systemd-run --user --scope --quiet --collect --unit=tq-verify-[{]task[}] -p MemoryMax=32G -p MemorySwapMax=0 -p RuntimeMaxSec=45min --'.*" pool.serviceConfig.ExecStart
        != null;
    }
    {
      # `systemd-run --user` from a system unit needs the user's runtime
      # directory and bus: without them every gate returned 1 (proven live).
      name = "pool-carries-the-user-bus";
      pass =
        builtins.any (e: builtins.match "XDG_RUNTIME_DIR=/run/user/[0-9]+" e != null) (
          pool.serviceConfig.Environment or [ ]
        )
        && builtins.any (
          e: builtins.match "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/[0-9]+/bus" e != null
        ) (pool.serviceConfig.Environment or [ ]);
    }
    {
      name = "pool-resource-ceilings";
      pass =
        pool.serviceConfig.MemoryMax or null == "8G"
        && pool.serviceConfig.MemorySwapMax or null == "4G"
        && pool.serviceConfig.CPUQuota or null == "400%";
    }
    {
      name = "pool-runs-as-primary-user";
      pass = pool.serviceConfig.User == "lars" && pool.serviceConfig.Group == "users";
    }
    {
      name = "pool-ordered-after-storage-dir";
      pass = builtins.elem "tq-storage-dir.service" (pool.after or [ ]);
    }
    {
      # Boot-transaction bound (2026-10-19; reshaped 2026-10-26): the PSI
      # entry-gate REFUSE loop (upstream Restart=on-failure, RestartSec=30s)
      # kept boot 0 (2026-10-18) open ~2min while the gate refired ×5 INSIDE
      # multi-user.target's wait set. The unit must live PAST the boot
      # transaction — now via late-applications membership (the direct
      # after=multi-user edge was the gitea-runner ordering-cycle class,
      # 2026-10-26; enforced graph-wide by ordering-cycle-audit.nix).
      name = "pool-post-gate-late-applications";
      pass = builtins.elem "late-applications.target" (pool.wantedBy or [ ]);
    }
    {
      # The backward edge must stay GONE: after=multi-user on a
      # multi-user-reachable unit re-arms the deleted-start-job cycle class.
      name = "pool-no-multi-user-after-edge";
      pass = !builtins.elem "multi-user.target" (pool.after or [ ]);
    }
    {
      # The storm gate (2026-12-19, the third "tq Agent Pool Service"
      # regression): the entry gate is the unit's ExecCondition, reached
      # through the admission wrapper. A refusal SKIPS the start (the unit
      # lands inactive, not failed: no start of the budget spent, and the
      # Gatus failed-state check stays quiet) and tq-agent-pool-repull.timer
      # is the retry. It must not be an ExecStartPre again: a failing start
      # churned the budget and paged on every storm longer than 20 min. The
      # whole argument tail is pinned: band, trip window, the stamp path.
      name = "pool-entry-gate-is-exec-condition";
      pass =
        let
          cond = pool.serviceConfig.ExecCondition or "";
        in
        lib.hasInfix "/bin/tq-pool-admission --name tq-agent-pool --psi-max 30 --trip-window-min 0 --refusal-stamp /var/lib/tq-agent-pool/entry-gate.refused" cond
        # toList: the option takes a bare string too, and a gate moved back
        # as one must fail THIS pin, not the eval.
        && !builtins.any (lib.hasInfix "maintenance-entry-gate") (
          lib.toList (pool.serviceConfig.ExecStartPre or [ ])
        );
    }
    {
      # Suffix match, not full-string equality: the module's ExecStart embeds
      # the overrideAttrs-wrapped package path (2026-10-02), so only the
      # "/bin/tq serve --addr 127.0.0.1:<port>" tail is stable — which still
      # pins the binary basename, every flag, the loopback addr, and the port.
      name = "serve-exact-execstart-loopback-port";
      pass = lib.hasSuffix "/bin/tq serve --addr 127.0.0.1:${toString ports.tq}" serve.serviceConfig.ExecStart;
    }
    {
      # CRUSH-SERVER FLIP STATE (2026-11-01): routing is NOT active — the
      # pool ExecStart carries no --crush-server until the staged line in
      # modules/nixos/services/tq-agent-pool.nix activates WITH the lock
      # float past the upstream option (2026-10-07 version-coupling rule).
      # At the flip commit, REPLACE this pin with the socket-suffix pins:
      #   pool:   hasSuffix "--crush-server /mnt/pool/services/tq/crush-pool.sock"
      #   serve:  hasSuffix "/bin/tq serve --addr 127.0.0.1:<port> --crush-server /mnt/pool/services/tq/crush-pool.sock"
      name = "crush-server-flip-not-yet-active";
      pass =
        !builtins.any (lib.hasInfix "--crush-server") (
          [ pool.serviceConfig.ExecStart ]
          ++ lib.toList (pool.serviceConfig.ExecStartPre or [ ])
          ++ [ (pool.serviceConfig.ExecCondition or "") ]
        );
    }
    {
      name = "serve-writable-journal-dir";
      pass = builtins.elem "/mnt/pool/services/tq" (serve.serviceConfig.ReadWritePaths or [ ]);
    }
    {
      name = "storage-dir-mount-gated";
      pass = storage.unitConfig.RequiresMountsFor == [ "/mnt/pool/services/tq" ];
    }
    {
      # Regression guard for the 2026-09-08 tolerance fix: bootstrap is a
      # purely local oneshot — network-online must NOT come back. The
      # mnt-pool.mount ordering edge joined with the 2026-11-24 mount-gating
      # wave (ConditionPathIsDirectory wrong-skip guard, module comment).
      name = "bootstrap-after-storage-dir-only-no-network-online";
      pass =
        bootstrap.after == [
          "tq-storage-dir.service"
          "mnt-pool.mount"
        ];
    }
    {
      name = "bootstrap-runs-as-primary-user-no-run";
      pass =
        bootstrap.serviceConfig.User == "lars"
        && lib.hasInfix "--no-run" (execStartText bootstrap)
        && lib.hasSuffix "/bin/tq" (firstToken (execStartText bootstrap));
    }
    {
      # 2026-11-24 model split (auto-debug directive): SystemNix — the repo
      # every incident-minted fix task targets — runs the FULL glm-5.4
      # flagship, CV + go-taskqueue keep the Flash pin (repo-wide pin until
      # the upstream per-incident model seam: docs/todo/upstream.md).
      # SystemNix's line is repo-owned: thinking is switched by the SLOT's
      # `--think` in crush v0.102.0, which tq bootstrap's template cannot
      # render (it re-renders the managed block on every deploy and would
      # drop the flag), so the slot line lives in .crushrc instead and the
      # SystemNix invocation deliberately carries no --model.
      name = "bootstrap-model-split-systemnix-repo-owned-others-flash";
      pass =
        let
          starts = bootstrap.serviceConfig.ExecStart;
          flashInvocation = builtins.elemAt starts 0;
          systemnixInvocation = builtins.elemAt starts 1;
        in
        !lib.hasInfix "--model" systemnixInvocation
        && lib.hasInfix "--verify" systemnixInvocation
        && lib.hasInfix "SystemNix=nix flake check --no-build" systemnixInvocation
        && lib.hasInfix "--model zai/glm-5.3-flash" flashInvocation
        && lib.hasInfix "model large zai/glm-5.4 --think --reasoning-effort max" (
          builtins.readFile ../.crushrc
        );
    }
    {
      # Name match, not identity: overrideAttrs (2026-10-02) changes the
      # derivation identity, but the name pins it to the pool's tq CLI — the
      # guarded regression is the CLI vanishing from systemPackages entirely.
      name = "tq-cli-on-system-path";
      pass = builtins.any (p: p == fakeTq || p.name == fakeTqName) on.environment.systemPackages;
    }
    {
      # Storm re-pull (2026-12-12, the "tq Agent Pool Service" regression):
      # a skipped start leaves the pool inactive with nothing to restart it,
      # so the gate records its verdict in a stamp inside the unit's own
      # state dir and a timer re-pulls a not-running pool IFF that stamp
      # says the last verdict was a refusal. (Until 2026-12-19 the refusal
      # was a FAILED start that spent the 40-per-1800 s budget, and a storm
      # longer than it left the pool start-limit-hit: 2 h on 2026-11-25,
      # 2 d 13 h on 2026-12-08.)
      name = "pool-entry-gate-records-refusals";
      pass = lib.hasInfix "--refusal-stamp /var/lib/tq-agent-pool/entry-gate.refused" (
        pool.serviceConfig.ExecCondition or ""
      );
    }
    {
      # The stamp's directory must exist before the very first gated start
      # (ExecCondition runs inside it): the unit's own StateDirectory.
      name = "pool-stamp-dir-is-unit-state-dir";
      # NixOS renders the listOf-str option as one unit-file string.
      pass =
        let
          sd = pool.serviceConfig.StateDirectory or [ ];
        in
        sd == "tq-agent-pool" || sd == [ "tq-agent-pool" ];
    }
    {
      # The re-pull helper (tqGateRepull) runs as capability-less root
      # under harden{} and only tests the stamp for existence, so it depends
      # on nothing but the stamp directory's world-search bit. The directory
      # belongs to the pool user: 0700 or 0750 would hide the stamp from the
      # helper and the re-pull would go silently inert while every other
      # case here stays green.
      name = "pool-stamp-dir-stays-world-searchable";
      pass = pool.serviceConfig.StateDirectoryMode or "" == "0755";
    }
    {
      # Every minute: since the gate is a skip the pool has no restart loop
      # for a refusal, so the timer's cadence is the retry-until-calm
      # contract (the 30-s loop before 2026-12-19).
      name = "repull-timer-armed";
      pass =
        on.systemd.timers.tq-agent-pool-repull.wantedBy or [ ] == [ "timers.target" ]
        && on.systemd.timers.tq-agent-pool-repull.timerConfig.OnCalendar or "" == "*:0/1";
    }
    {
      # The heal must stay CONDITIONED: it asks the same gate as the pool's
      # own gate (ExecCondition: a storm-time tick skips for free) and
      # reaches the pool unit only through the stamp-guarded helper. A
      # genuine crash-loop (admitted, then failed) carries no stamp and
      # must keep its failed state: the Gatus check keeps meaning "failed".
      name = "repull-is-gate-and-stamp-guarded";
      pass =
        let
          repull = on.systemd.services.tq-agent-pool-repull;
          cond = repull.serviceConfig.ExecCondition or "";
          start = repull.serviceConfig.ExecStart;
        in
        lib.hasInfix "maintenance-entry-gate" cond
        && lib.hasInfix "--psi-max 30" cond
        && lib.hasInfix "--unit tq-agent-pool.service --stamp /var/lib/tq-agent-pool/entry-gate.refused" start
        && repull.serviceConfig.Type or "" == "oneshot"
        && repull.serviceConfig.Restart or "" == "no";
    }
    {
      name = "disabled-yields-no-repull-units";
      pass =
        !builtins.hasAttr "tq-agent-pool-repull" off.systemd.services
        && !builtins.hasAttr "tq-agent-pool-repull" off.systemd.timers;
    }
    {
      name = "disabled-yields-no-units";
      pass = !builtins.hasAttr "tq-agent-pool" off.systemd.services;
    }
  ];

  broken = map (c: c.name) (builtins.filter (c: !c.pass) cases);
in
if broken == [ ] then
  pkgs.runCommand "tq-agent-pool-house-wiring-test" { } "touch $out"
else
  throw ''
    tq-agent-pool house wiring regression: ${toString broken}
    The SystemNix overlay invariants (primary-user pool, pool journal,
    sops bridge, mount gates, bootstrap shape) must hold — see
    tests/test-tq-agent-pool.nix and modules/nixos/services/tq-agent-pool.nix.
  ''
