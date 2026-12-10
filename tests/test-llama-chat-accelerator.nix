# Pin for the llama-chat accelerator switch (pure eval, no VM; 2026-11-28
# iGPU flip).
#
# services.llama-chat.accelerator decides where the 23.4 GB chat model runs.
# "cpu" is the page-cache posture this host ran 2026-10-05..2026-11-27;
# "igpu" moves every layer into GTT through the HIP build. The iGPU unit's
# shape is what keeps it working and keeps it bounded — the render group +
# strict device cgroup are what let a non-root unit reach /dev/kfd without
# touching the NPU node (the 2026-09-04 D-state corpse class), and
# `--load-mode none` keeps the load off the mmap upload that carries the
# llama.cpp #19482 ROCr spin. This check makes each half a tested invariant,
# and pins that "cpu" stays byte-for-byte the old unit.
#
# Same rationale as test-inboxclean-paperless.nix: a MINIMAL nixosSystem,
# not evo-x2.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;

  llamaChatModule =
    (import ../modules/nixos/services/llama-chat.nix { }).flake.nixosModules.llama-chat;
  # Co-import: the module declares a services.integration entry.
  integrationModule =
    (import ../modules/nixos/services/integration.nix { }).flake.nixosModules.integration;
  idleActivityHelper = import ../modules/nixos/services/_llama-idle-activity.nix {
    inherit lib pkgs;
  };

  primaryUserStub = {
    options.users.primaryUser = lib.mkOption { type = lib.types.str; };
    config.users.primaryUser = "lars";
  };

  eval =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = [
        llamaChatModule
        integrationModule
        primaryUserStub
        # psi-wait-gate lives in the SystemNix overlay, not in plain nixpkgs:
        # stub it so the unit's ExecStartPre renders without the overlay.
        {
          nixpkgs.pkgs = pkgs.extend (
            _final: prev: {
              psi-wait-gate = prev.runCommand "psi-wait-gate-stub" {
                meta.mainProgram = "psi-wait-gate";
              } ''
                mkdir -p $out/bin
                touch $out/bin/psi-wait-gate
              '';
            }
          );
        }
        {
          system.stateVersion = "26.11";
          services.llama-chat.enable = true;
        }
        extra
      ];
    }).config;

  igpu = eval { services.llama-chat.accelerator = "igpu"; };
  cpu = eval { };
  tuned = eval {
    services.llama-chat.accelerator = "igpu";
    services.llama-chat.rocblasHipblaslt = true;
    services.llama-chat.kvCacheType = "q8_0";
    services.llama-chat.router.enable = false;
  };

  igpuUnit = igpu.systemd.services.llama-chat;
  cpuUnit = cpu.systemd.services.llama-chat;

  igpuExec = igpuUnit.serviceConfig.ExecStart;
  cpuExec = cpuUnit.serviceConfig.ExecStart;

  hasAllow =
    sc: needle: builtins.any (entry: lib.hasPrefix needle (toString entry)) (sc.DeviceAllow or [ ]);

  cases = [
    {
      name = "igpu: ExecStart lost --gpu-layers";
      pass = lib.hasInfix " --gpu-layers all " igpuExec;
    }
    {
      name = "igpu: ExecStart lost --load-mode none (the #19482 mmap escape)";
      pass = lib.hasInfix " --load-mode none " igpuExec;
    }
    {
      name = "igpu: ExecStart lost --parallel 1 (the 2026-11-25 request-time wedge mitigation)";
      pass = lib.hasInfix " --parallel 1 " (igpuExec + " ");
    }
    {
      name = "igpu: no render group — /dev/kfd is unreachable for a non-root unit";
      pass = igpuUnit.serviceConfig.SupplementaryGroups or [ ] == [ "render" ];
    }
    {
      name = "igpu: device policy is not strict";
      pass = igpuUnit.serviceConfig.DevicePolicy or "" == "strict";
    }
    {
      name = "igpu: /dev/kfd missing from DeviceAllow";
      pass = hasAllow igpuUnit.serviceConfig "/dev/kfd";
    }
    {
      name = "igpu: char-drm missing from DeviceAllow";
      pass = hasAllow igpuUnit.serviceConfig "char-drm";
    }
    {
      name = "igpu: HSA_OVERRIDE_GFX_VERSION missing from the unit environment";
      pass = igpuUnit.environment.HSA_OVERRIDE_GFX_VERSION or "" == "11.5.1";
    }
    {
      name = "igpu: HSA_ENABLE_SDMA missing from the unit environment";
      pass = igpuUnit.environment.HSA_ENABLE_SDMA or "" == "0";
    }
    {
      name = "igpu: LD_LIBRARY_PATH no longer names the ROCm runtime";
      pass = lib.hasInfix "rocm-runtime" (igpuUnit.environment.LD_LIBRARY_PATH or "");
    }
    {
      name = "igpu: package is not the HIP build ai-stack ships (two surfaces forked)";
      pass =
        igpu.services.llama-chat.package.outPath == (pkgs.llama-cpp.override { rocmSupport = true; })
        .outPath;
    }
    {
      name = "igpu: unit description no longer names the iGPU posture";
      pass = lib.hasInfix "iGPU" igpuUnit.description;
    }
    {
      name = "cpu: ExecStart grew GPU flags";
      pass = !(lib.hasInfix "--gpu-layers" cpuExec || lib.hasInfix "--load-mode" cpuExec);
    }
    {
      name = "cpu: unit gained a render group";
      pass = cpuUnit.serviceConfig.SupplementaryGroups or [ ] == [ ];
    }
    {
      name = "cpu: unit gained a device policy";
      pass = !(cpuUnit.serviceConfig ? DevicePolicy);
    }
    {
      name = "cpu: unit gained ROCm environment";
      pass =
        !(cpuUnit.environment ? HSA_OVERRIDE_GFX_VERSION) && !(cpuUnit.environment ? LD_LIBRARY_PATH);
    }
    {
      name = "cpu: package is no longer the plain llama.cpp build";
      pass = cpu.services.llama-chat.package == pkgs.llama-cpp;
    }
    {
      # Not accelerator-specific, but it unloads THIS backend: the idle check
      # splices the helper as `if ${templateActivity} ...`, so the export must
      # be the executable path. As the bare derivation every check ran the
      # store directory (exit 126), read as "no activity", and stopped the
      # backend at the first check after 10 min (live 2026-11-28 02:57).
      name = "idle-activity helper exports the derivation root instead of the executable — every idle check stops its backend";
      pass = lib.hasSuffix "/bin/template-activity-since" idleActivityHelper.templateActivity;
    }
    {
      name = "bridge: stderr is not routed to the journal, so with StandardOutput=socket it inherits the client socket and the router gate's verdict line opens the HTTP response (ai-meter 502, llama.home.lan 502; live 2026-12-06)";
      pass = igpu.systemd.services."llama-chat@".serviceConfig.StandardError or "" == "journal";
    }
    {
      name = "socket: MaxConnections is back under 64, so gate-parked bridges exhaust the ceiling and systemd resets every further client (live 2026-12-06)";
      pass = (igpu.systemd.sockets.llama-chat.socketConfig.MaxConnections or 0) >= 64;
    }
    {
      name = "tuning: rocblasHipblaslt no longer exports ROCBLAS_USE_HIPBLASLT=1";
      pass = tuned.systemd.services.llama-chat.environment.ROCBLAS_USE_HIPBLASLT or "" == "1";
    }
    {
      name = "tuning: default posture gained ROCBLAS_USE_HIPBLASLT (the knob must stay opt-in)";
      pass = !(igpuUnit.environment ? ROCBLAS_USE_HIPBLASLT);
    }
    {
      name = "tuning: kvCacheType no longer reaches the server command line";
      pass = lib.hasInfix " --cache-type-k q8_0 --cache-type-v q8_0 " (
        tuned.systemd.services.llama-chat.serviceConfig.ExecStart + " "
      );
    }
    {
      name = "tuning: default posture quantized the KV cache (the knob must stay opt-in)";
      pass = !(lib.hasInfix "--cache-type" igpuExec);
    }
  ];

  broken = map (c: c.name) (builtins.filter (c: !c.pass) cases);

  # Artifact-level pins for the bridge's gate POLICY. The gate lives inside the
  # rendered proxy script, so a case above (which sees only eval values) cannot
  # assert on it — this build greps the real script instead. Both properties
  # were live failures on 2026-12-07:
  #   * keying the cold check on "ANY preset model unloaded" made it
  #     permanently true once router.models gained a secondary (bonsai), so
  #     every connection paid the gate;
  #   * "--on-exhausted refuse" with a 900 s budget turned every cold request
  #     during an IO storm into a dead client (38 refused backend starts vs 13
  #     successful since 2026-11-25).
  gatePolicyCheck = pkgs.runCommand "llama-chat-gate-policy-check" { } ''
    script=${igpu.systemd.services."llama-chat@".serviceConfig.ExecStart}
    fail() { echo "llama-chat gate policy check FAILED: $1"; exit 1; }
    grep -qF -- "--on-exhausted proceed" "$script" \
      || fail "the bridge gate refuses at budget exhaustion again, so a storm turns every cold request into a dead client"
    grep -qF -- "--max-wait-sec 180" "$script" \
      || fail "the bridge gate's wait budget drifted from 180 s"
    grep -qF 'select(.id == $id)' "$script" \
      || fail "the gate no longer keys its cold check on the primary model id"
    if grep -qF "all_loaded" "$script"; then
      fail "the gate keys on the whole router catalogue again: a permanently unloaded secondary keeps it closed for every request"
    fi
    touch $out
  '';
in
if broken == [ ] then
  gatePolicyCheck
else
  pkgs.runCommand "llama-chat-accelerator-render-test" { } ''
    echo "llama-chat accelerator render test FAILED for: ${lib.concatStringsSep ", " broken}"
    exit 1
  ''
