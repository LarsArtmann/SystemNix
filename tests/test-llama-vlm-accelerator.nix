# Pin for the llama-vlm accelerator switch (pure eval, no VM; 2026-12-05
# iGPU flip of the two vision servers).
#
# services.llama-vlm.accelerator decides where every vision model runs.
# "igpu" moves each layer into GTT through the HIP build; the unit shape
# that keeps it working is llama-chat's: the render group + strict device
# cgroup (a non-root unit reaches /dev/kfd, never the NPU node), the ROCm
# runtime env, and `--gpu-layers all --load-mode none --parallel 1`. This
# check makes each half a tested invariant per server, and pins that "cpu"
# stays the old unit: no GPU flag, no render group, no device policy.
#
# A MINIMAL nixosSystem, not evo-x2 (test-llama-chat-accelerator.nix
# rationale).
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;
  inherit ((import ../lib/ports.nix)) ports;

  llamaVlmModule = (import ../modules/nixos/services/llama-vlm.nix { }).flake.nixosModules.llama-vlm;

  # Stub: the module declares services.gatus-coverage-audit.allowPorts, and the
  # real audit module pulls the whole nixos-modules flake into the eval.
  gatusCoverageStub = {
    options.services.gatus-coverage-audit.allowPorts = lib.mkOption {
      type = lib.types.listOf lib.types.int;
      default = [ ];
    };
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
        llamaVlmModule
        gatusCoverageStub
        primaryUserStub
        # psi-wait-gate lives in the SystemNix overlay, not in plain nixpkgs.
        {
          nixpkgs.pkgs = pkgs.extend (
            _final: prev: {
              psi-wait-gate =
                prev.runCommand "psi-wait-gate-stub"
                  {
                    meta.mainProgram = "psi-wait-gate";
                  }
                  ''
                    mkdir -p $out/bin
                    touch $out/bin/psi-wait-gate
                  '';
            }
          );
        }
        {
          system.stateVersion = "26.11";
          services.llama-vlm = {
            enable = true;
            servers.dummy = {
              port = ports.llama-vlm-e4b;
              backendPort = ports.llama-vlm-e4b-backend;
              modelPath = "/tmp/model.gguf";
              mmprojPath = "/tmp/mmproj.gguf";
              extraArgs = [
                "--alias"
                "dummy"
              ];
            };
            # The defaults: the projector is looked for beside the model at
            # every start, and the unit does not start without one.
            servers.plain = {
              port = ports.llama-vlm-e4b + 1;
              backendPort = ports.llama-vlm-e4b + 2;
              modelPath = "/tmp/other.gguf";
            };
          };
        }
        extra
      ];
    }).config;

  igpu = eval { services.llama-vlm.accelerator = "igpu"; };
  cpu = eval { };

  igpuUnit = igpu.systemd.services.llama-vlm-dummy;
  cpuUnit = cpu.systemd.services.llama-vlm-dummy;
  igpuExec = igpuUnit.serviceConfig.ExecStart;
  cpuExec = cpuUnit.serviceConfig.ExecStart;

  hasAllow =
    sc: needle: builtins.any (entry: lib.hasPrefix needle (toString entry)) (sc.DeviceAllow or [ ]);

  cases = [
    {
      name = "igpu: ExecStart lost --gpu-layers all";
      pass = lib.hasInfix " --gpu-layers all " igpuExec;
    }
    {
      name = "igpu: ExecStart lost --load-mode none";
      pass = lib.hasInfix " --load-mode none " igpuExec;
    }
    {
      name = "igpu: ExecStart lost --parallel 1";
      pass = lib.hasInfix " --parallel 1 " igpuExec;
    }
    {
      # The projector is mounted at start by llama-mmproj-exec
      # (lib/llama-mmproj.nix), not written into the unit: the wrapper gets
      # the model and the projector named as a path.
      name = "igpu: ExecStart no longer runs the server through llama-mmproj-exec with the projector named as a path (the vision projector would never be mounted)";
      pass = lib.hasInfix "/llama-mmproj-exec auto /tmp/model.gguf /tmp/mmproj.gguf -- " igpuExec;
    }
    {
      name = "igpu: a server without a named projector no longer requires the one beside its model (a vision server would start without vision)";
      pass = lib.hasInfix "/llama-mmproj-exec require /tmp/other.gguf - -- " (
        igpu.systemd.services.llama-vlm-plain.serviceConfig.ExecStart
      );
    }
    {
      # A projector named as a path that is not there is an assertion where
      # the model's directory is (lib/llama-mmproj.nix), as the older
      # mmprojPath spelling names it too. Pure evaluation answers pathExists
      # for store paths alone (false for /tmp, for /data), so this model sits
      # beside the test, in the source copy; a model under /data is the start
      # script's to check.
      name = "igpu: a projector named as a path that is not there is not caught by an assertion";
      pass =
        builtins.any (a: !a.assertion && lib.hasInfix "does not exist" a.message)
          (eval {
            services.llama-vlm.servers.dummy.modelPath =
              lib.mkForce "${dirOf (toString ./default.nix)}/model.gguf";
            services.llama-vlm.servers.dummy.mmprojPath =
              lib.mkForce "${dirOf (toString ./default.nix)}/nope.gguf";
          }).assertions;
    }
    {
      name = "igpu: GPU flags must precede the server's own extraArgs";
      pass =
        (lib.stringLength (builtins.head (lib.splitString " --gpu-layers " igpuExec)))
        < (lib.stringLength (builtins.head (lib.splitString " --alias dummy" igpuExec)));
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
      name = "igpu: package is not the HIP build (forked from llama-chat's)";
      pass =
        igpu.services.llama-vlm.package.outPath == (pkgs.llama-cpp.override { rocmSupport = true; })
        .outPath;
    }
    {
      name = "igpu: MemoryMax no longer rendered";
      pass = igpuUnit.serviceConfig.MemoryMax == "24G";
    }
    {
      name = "cpu: ExecStart grew GPU flags";
      pass =
        !(
          lib.hasInfix "--gpu-layers" cpuExec
          || lib.hasInfix "--load-mode" cpuExec
          || lib.hasInfix "--parallel" cpuExec
        );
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
      pass = cpu.services.llama-vlm.package == pkgs.llama-cpp;
    }
    {
      # With StandardInput=socket systemd makes stdout AND stderr the client
      # socket, so one proxy diagnostic line ("backend ... not reachable
      # within 300 s") opens the HTTP response with plain text and every
      # strict client parser rejects it — the llama-chat 2026-12-06 outage
      # (ai-meter answered 502 "malformed HTTP status code").
      name = "bridge: stderr is not routed to the journal, so the proxy's own diagnostics open the client's HTTP response";
      pass = igpu.systemd.services."llama-vlm-dummy@".serviceConfig.StandardError or "" == "journal";
    }
  ];

  broken = map (c: c.name) (builtins.filter (c: !c.pass) cases);
in
if broken == [ ] then
  pkgs.runCommand "llama-vlm-accelerator-render-test" { } "touch $out"
else
  pkgs.runCommand "llama-vlm-accelerator-render-test" { } ''
    echo "llama-vlm accelerator render test FAILED for: ${lib.concatStringsSep ", " broken}"
    exit 1
  ''
