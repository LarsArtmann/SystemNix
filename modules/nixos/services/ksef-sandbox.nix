# ksef-sandbox: the service form of ksef-sandbox
# (github:LarsArtmann/ksef-sandbox) — the stand-in for Poland's KSeF (the
# national e-invoice system) that the invoice tools of this host talk to
# instead of the real one.
#
# What the binary is, read in its sources at fe338df (the locked revision):
#   - `ksef serve` listens on ":<port>", EVERY interface
#     (internal/server/server.go:125-131). A `server.host` default exists
#     (cmd/ksef/main.go:848) and is read by no code; serve has no host flag
#     (--mode, --port, --config, --v2-log, --store). The kernel's address
#     filter keeps the port to loopback here: in a system unit it drops what
#     arrives for the unit from any other address (the VM test pins it with
#     this very listener).
#   - The emulator makes no outbound call (internal/ksef/emulator holds no
#     HTTP client; the module's two clients are the adapter's and the
#     separate demo-poland app's). The filter costs nothing.
#   - It writes one file, its store, atomically under the path --store names
#     (internal/ksef/emulator/persistence.go:62-80): the sessions and
#     invoices its clients sent. A stand-in's state: derived from its
#     clients' calls and rebuilt by them, so it is in no backup set.
#   - ksef-demo mode is the emulator's demo mode (the flags' own words at
#     cmd/ksef/main.go:645); the production_client and the adapter are not
#     on this path.
#   - It serves no page ("/" and "/static/…" answer 404) and has no sign-in.
#     So it has no vHost and no name in local DNS: its clients are on this
#     host and reach it on loopback.
#   - /healthz is the emulator's own (internal/ksef/emulator/routes.go:76-89:
#     a map, so its keys sorted) and names the service; POST
#     /v2/auth/challenge reads no input and answers a fresh challenge
#     (routes.go:164-173) — the first step of every submission.
{
  inputs,
  ...
}:
{
  flake.nixosModules.ksef-sandbox =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.ksef-sandbox;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ports
        ioTier
        ;
      unit = "ksef-sandbox";
      src = inputs.ksef-sandbox;
      bin = lib.getExe cfg.package;
      stateDir = "/var/lib/${unit}";
      storePath = "${stateDir}/state.json";
      healthUrl = "http://127.0.0.1:${toString cfg.port}/healthz";
      startContract = {
        Type = "exec";
        TimeoutStartSec = "90s";
        ExecStartPost = "${lib.getExe pkgs.curl} -sf -o /dev/null --max-time 3 --retry 30 --retry-delay 2 --retry-all-errors ${healthUrl}";
      };
      svc = config.systemd.services.${unit}.serviceConfig;
    in
    {
      options.services.${unit} = {
        enable = lib.mkEnableOption "ksef-sandbox, the stand-in for Poland's KSeF";
        package = lib.mkOption {
          type = lib.types.package;
          default = src.packages.${pkgs.stdenv.hostPlatform.system}.default;
          description = "The ksef-sandbox package (the ksef binary).";
        };
        port = lib.mkOption {
          type = lib.types.port;
          default = ports.${unit};
          description = "Loopback port of the emulator (lib/ports.nix).";
        };
      };
      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          (lib.optionalAttrs (options ? services.integration) {
            # No vHost and no name in local DNS: a monitored-only tile.
            services.integration.${unit} = {
              enable = true;
              subdomain = null;
              inherit unit;
              inherit (cfg) port;
              vHost.layer = "none";
              checks = [
                {
                  name = "${unit}";
                  group = "Finance";
                  path = "/healthz";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"service\":\"ksef-sandbox v2 emulator\"*)"
                    "[BODY] == pat(*\"status\":\"ready\"*)"
                  ];
                  alert = "${unit} down: the KSeF emulator no longer answers ready on loopback. Check: systemctl status ${unit}, journalctl -u ${unit}";
                }
                {
                  # The first step of every submission: a challenge is
                  # answered. The same POST is run in
                  # tests/test-ksef-sandbox-vm.nix.
                  name = "${unit} auth challenge";
                  group = "Finance";
                  path = "/v2/auth/challenge";
                  method = "POST";
                  interval = "5m";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"challenge\":\"*)"
                  ];
                  alert = "${unit} challenge broken: POST /v2/auth/challenge no longer answers a challenge — no submission can start. Check: journalctl -u ${unit}, and the version of ${unit}";
                }
              ];
              homepage = {
                name = "KSeF Sandbox";
                group = "Finance";
                description = "The stand-in for Poland's KSeF (loopback; the invoice tools' counterpart)";
                icon = "${unit}.svg";
                iconFile = ./ksef-sandbox.svg;
                checkUrl = healthUrl;
              };
              monitored = true;
            };
          })
          {
            assertions = [
              {
                assertion =
                  lib.toList svc.IPAddressAllow == [ "localhost" ] && lib.toList svc.IPAddressDeny == [ "any" ];
                message = "services.${unit}: the unit must keep IPAddressAllow=localhost with IPAddressDeny=any — the binary binds every interface (no host flag at fe338df) and the emulator makes no outbound call; the filter is what keeps the LAN out of the listener.";
              }
              {
                assertion =
                  lib.hasInfix " serve --mode ksef-demo --port " (lib.concatStringsSep " " (lib.toList svc.ExecStart))
                  && lib.hasInfix " --store ${storePath}" (lib.concatStringsSep " " (lib.toList svc.ExecStart));
                message = "services.${unit}: ExecStart must pass serve --mode ksef-demo, --port and --store ${storePath} — on its defaults the binary serves another mode from a relative store in a directory it cannot write.";
              }
              {
                assertion = svc.User or null == unit && lib.toList (svc.StateDirectory or [ ]) == [ unit ];
                message = "services.${unit}: the unit must run as ${unit} with StateDirectory ${unit} — the emulator's store is written under it.";
              }
              {
                assertion = lib.toList (svc.SuccessExitStatus or [ ]) == [ 1 ];
                message = "services.${unit}: SuccessExitStatus must hold 1 — the server ends with status 1 whenever it is stopped (its shutdown makes ListenAndServe return ErrServerClosed and main answers that with log.Fatal); without it every clean stop is a failure, pages through OnFailure, and an activation that restarts the unit can end exit 4 (the hydra evaluator's class).";
              }
            ];
            # A static user, not a dynamic one: the store outlives the unit.
            users.users.${unit} = {
              isSystemUser = true;
              group = unit;
            };
            users.groups.${unit} = { };
            systemd.services.${unit} = {
              description = "${unit}: the stand-in for Poland's KSeF (the emulator)";
              wantedBy = [ "multi-user.target" ];
              startLimitBurst = 5;
              startLimitIntervalSec = 300;
              inherit onFailure;
              restartTriggers = [ cfg.package ];
              serviceConfig = lib.mkMerge [
                {
                  ExecStart = "${bin} serve --mode ksef-demo --port ${toString cfg.port} --store ${storePath}";
                  User = unit;
                  Group = unit;
                  StateDirectory = unit;
                  StateDirectoryMode = "0700";
                  WorkingDirectory = stateDir;
                  # The server ends with status 1 whenever it is stopped:
                  # its shutdown makes ListenAndServe return ErrServerClosed
                  # and main answers that with log.Fatal
                  # (internal/server/server.go:160, cmd/ksef/main.go:718 at
                  # fe338df; read in the VM guest's journal on 2027-01-01:
                  # "Server failed: http: Server closed", then "Triggering
                  # OnFailure= dependencies"). Without this every clean stop
                  # is a failure, pages through OnFailure, and an activation
                  # that restarts the unit can end exit 4 — the hydra
                  # evaluator's and hermes' class. A server that keeps dying
                  # still trips the start limit; a start that never answers
                  # fails its start contract. The upstream fix is queued.
                  SuccessExitStatus = [ 1 ];
                  # Containment, both ways: the emulator calls no host, so
                  # the filter costs nothing; it refuses the process every
                  # connect but loopback, and it drops what arrives for the
                  # unit from any other address. This is a system unit's
                  # filter (in a USER unit the same two settings let the LAN
                  # through to a wildcard listener).
                  IPAddressAllow = "localhost";
                  IPAddressDeny = "any";
                }
                startContract
                (harden {
                  # Provisional until the VM test's reading (it prints
                  # MemoryCurrent after a start and a challenge).
                  MemoryMax = "256M";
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
