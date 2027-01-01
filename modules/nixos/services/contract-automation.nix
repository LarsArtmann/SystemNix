# contract-automation: the service form of german-business-contract-automation
# (GBCA, github:LarsArtmann/german-business-contract-automation) — the
# calculator, validator and document renderer for intercompany contracts.
#
# What the binary is, read in its sources at da772ed (the locked revision):
#   - It listens on ":<port>", EVERY interface: `Addr: ":" + config.Port`
#     (internal/server/server.go:132). The config key `server.host` exists
#     (a viper default, :215) and is read by no code. The firewall keeps the
#     port to loopback here (lib/default.nix loopbackOnlyTcpPort); the day
#     upstream reads its own key the rule stays true and costs nothing.
#   - It makes no file under `serve` (the writes are the CLI's render path,
#     cmd/business-contract-automation/main.go:269-382): no state, so no
#     StateDirectory and no backup. What it computes leaves as the answer.
#   - It has no sign-in and no account. Its door is the vHost's: forward-auth
#     outside the LAN, the LAN trusted, like every Layer 2 service.
#   - One outbound dependency, lazy: the ECB's exchange rates
#     (internal/infrastructure/ecb/http_client.go:50), fetched when a
#     calculation names a currency other than EUR. /health checks the
#     client's wiring and touches no network (ecb/cached_client.go:194-207).
#     So the unit's egress stays open; the kernel's address filter would cut
#     the ECB off along with everything else.
#   - It serves ./web/static relative to its working directory (:411): the
#     unit works in the flake input's root.
#   - PDF documents come from typst, found on the PATH
#     (internal/infrastructure/typst/compiler.go:118).
#   - Its rate limit is 60 requests a minute, burst 10 (:224-225): the
#     functional check below runs every five minutes.
#   - GET /api/template prints upstream's sample input, which carries real
#     names. Nothing of it is copied into this tree; the functional check
#     sends the neutral input beside this module instead.
{
  inputs,
  ...
}:
{
  flake.nixosModules.contract-automation =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.contract-automation;
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        onFailure
        ports
        ioTier
        loopbackOnlyTcpPort
        ;
      unit = "contract-automation";
      serviceUnit = "${unit}.service";
      subdomain = "contracts";
      publicHost = "${subdomain}.${config.networking.domain}";
      src = inputs.german-business-contract-automation;
      bin = lib.getExe cfg.package;
      healthUrl = "http://127.0.0.1:${toString cfg.port}/health";
      startContract = {
        Type = "exec";
        TimeoutStartSec = "90s";
        ExecStartPost = "${lib.getExe pkgs.curl} -sf -o /dev/null --max-time 3 --retry 30 --retry-delay 2 --retry-all-errors ${healthUrl}";
      };
      svc = config.systemd.services.${unit}.serviceConfig;

      # The neutral input of the functional check: two placeholder companies,
      # EUR only (no exchange-rate fetch), one loan each way. Sent the way
      # the page sends a form: application/x-www-form-urlencoded.
      probeYaml = lib.removeSuffix "\n" (builtins.readFile ./contract-automation-probe.yaml);
      hexDigits = "0123456789ABCDEF";
      percent =
        c:
        let
          b = lib.strings.charToInt c;
        in
        "%${builtins.substring (b / 16) 1 hexDigits}${builtins.substring (lib.mod b 16) 1 hexDigits}";
      formEncode =
        s:
        lib.concatMapStrings (c: if lib.match "[A-Za-z0-9._~-]" c != null then c else percent c) (
          lib.stringToCharacters s
        );
      probeBody = "yaml_content=${formEncode probeYaml}";

      configFile = pkgs.writeText "${unit}.yaml" ''
        environment: production
        server:
          port: "${toString cfg.port}"
          # Read by no code at da772ed (the listener is ":<port>"); kept for
          # the day upstream reads it. The firewall keeps the port to loopback
          # meanwhile.
          host: 127.0.0.1
        logging:
          level: info
          format: json
      '';
    in
    {
      imports = [
        {
          services.catalog.${unit} = {
            inherit subdomain;
            port = ports.${unit};
            description = "Intercompany contract calculator and document renderer";
            healthPath = "/health";
          };
        }
      ];
      options.services.${unit} = {
        enable = lib.mkEnableOption "contract-automation, the intercompany contract calculator";
        package = lib.mkOption {
          type = lib.types.package;
          default = src.packages.${pkgs.stdenv.hostPlatform.system}.default;
          description = "The GBCA package (business-contract-automation).";
        };
        port = lib.mkOption {
          type = lib.types.port;
          default = ports.${unit};
          description = "Loopback port of the server (lib/ports.nix).";
        };
      };
      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          (lib.optionalAttrs (options ? services.integration) {
            services.integration.${unit} = {
              enable = true;
              inherit subdomain;
              inherit unit;
              inherit (cfg) port;
              vHost.layer = "protected";
              vHost.probePaths = [ "/health" ];
              checks = [
                {
                  name = "${unit}";
                  group = "Finance";
                  path = "/health";
                  interval = "60s";
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*\"status\":\"healthy\"*)"
                  ];
                  alert = "${unit} down: ${publicHost} no longer answers healthy. Check: systemctl status ${unit}, journalctl -u ${unit}";
                }
                {
                  # The compute path, not just the listener: the validator
                  # reads a real contract structure and answers its green
                  # box (the API answers HTML fragments, whatever the request
                  # body's format says). The same POST is run in
                  # tests/test-contract-automation-vm.nix.
                  name = "${unit} validate";
                  group = "Finance";
                  path = "/api/validate";
                  interval = "5m";
                  method = "POST";
                  headers = {
                    "Content-Type" = "application/x-www-form-urlencoded";
                  };
                  body = probeBody;
                  conditions = [
                    "[STATUS] == 200"
                    "[BODY] == pat(*bg-green-50*)"
                  ];
                  alert = "${unit} validate probe broken: POST /api/validate no longer accepts the neutral contract structure. Check: journalctl -u ${unit}, and the version of ${unit}";
                }
              ];
              homepage = {
                name = "Contract Automation";
                group = "Finance";
                description = "Intercompany contracts: validate, calculate, render";
                href = "https://${publicHost}/calculate";
                icon = "${unit}.svg";
                iconFile = ./contract-automation.svg;
                checkUrl = healthUrl;
              };
              monitored = true;
            };
          })
          (loopbackOnlyTcpPort cfg.port)
          {
            assertions = [
              {
                assertion = config.networking.firewall.enable;
                message = "services.${unit}: the binary binds every interface (no host switch at da772ed) — networking.firewall.enable is what renders the rule that keeps the port to loopback.";
              }
              {
                assertion = lib.hasInfix "--dport ${toString cfg.port} ! -i lo -j REJECT" config.networking.firewall.extraCommands;
                message = "services.${unit}: the firewall must reject every interface but loopback on port ${toString cfg.port} (loopbackOnlyTcpPort) — the binary's listener is open to the LAN without it.";
              }
              {
                assertion = svc.DynamicUser or false;
                message = "services.${unit}: the unit must run under DynamicUser — the server keeps no state.";
              }
              {
                assertion = lib.hasInfix " serve --config " (lib.concatStringsSep " " (lib.toList svc.ExecStart));
                message = "services.${unit}: ExecStart must pass the rendered config file (serve --config …), or the binary reads a file of a home that does not exist.";
              }
              {
                assertion = lib.elem pkgs.typst config.systemd.services.${unit}.path;
                message = "services.${unit}: typst must be on the unit's path (systemd.services.<unit>.path) — the server finds it on the PATH (typst/compiler.go:118); without it the unit starts healthy and every PDF is a 503.";
              }
            ];
            systemd.services.${unit} = {
              description = "${unit}: the intercompany contract calculator and document renderer";
              wantedBy = [ "multi-user.target" ];
              startLimitBurst = 5;
              startLimitIntervalSec = 300;
              inherit onFailure;
              restartTriggers = [
                cfg.package
                configFile
              ];
              # typst is found on the PATH. This is the unit's `path`, which
              # NixOS renders into the unit's environment; `Path` is no key
              # of [Service] (systemd logs "Unknown key 'Path' … ignoring"
              # and the unit starts healthy without the tool: every PDF a
              # 503 — read in the VM test's guest journal, 2027-01-01).
              path = [ pkgs.typst ];
              serviceConfig = lib.mkMerge [
                {
                  ExecStart = "${bin} serve --config ${configFile}";
                  # The server serves ./web/static and ./web/static/assets
                  # relative to where it runs.
                  WorkingDirectory = src.outPath;
                  DynamicUser = true;
                }
                startContract
                (harden {
                  # Not measured beyond the probe, which ran under 1G with a
                  # PDF rendered; the VM test reads MemoryCurrent after a
                  # validation, a calculation and a PDF.
                  MemoryMax = "1G";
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
