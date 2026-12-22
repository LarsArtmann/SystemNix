# Pin for the llama-chat accelerator switch and its load mode (pure eval, no
# VM; 2026-11-28 iGPU flip, 2026-12-11 Qwen4 brain swap).
#
# services.llama-chat.accelerator decides where the chat model runs. "cpu"
# is the page-cache posture this host ran 2026-10-05..2026-11-27; "igpu"
# moves every layer into GTT through the HIP build. The iGPU unit's shape is
# what keeps it working and keeps it bounded — the render group + strict
# device cgroup are what let a non-root unit reach /dev/kfd without
# touching the NPU node (the 2026-09-04 D-state corpse class), and
# `loadMode` spells the load mode out instead of riding on llama.cpp's
# `auto`. This check makes each half a tested invariant, pins that "cpu"
# stays byte-for-byte the old unit, and pins the brain swap's contract in
# the generated router preset (model id, shard-1 path, context, thinking)
# and in the hard-coded copies of the id and path (the two paperless
# fallbacks, the cold-load bench's fallback model), and it pins the slot
# rendering (slots x ctxSize in every preset, an explicit `--parallel N
# --no-kv-unified`). A future brain swap updates the preset pins below
# deliberately; the `llamachat` group of scripts/negative-test-lints.sh
# proves each pin red.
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
  # The crush rc lines (plain lens + thinking lens), rendered standalone.
  crushRcHelper = import ../modules/nixos/services/_llama-chat-crush.nix lib;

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
          services.llama-chat.enable = true;
        }
        extra
      ];
    }).config;

  igpu = eval { services.llama-chat.accelerator = "igpu"; };
  cpu = eval { };
  noneMode = eval {
    services.llama-chat.accelerator = "igpu";
    services.llama-chat.loadMode = "none";
  };
  tuned = eval {
    services.llama-chat.accelerator = "igpu";
    services.llama-chat.rocblasHipblaslt = true;
    services.llama-chat.kvCacheType = "q8_0";
    services.llama-chat.router.enable = false;
  };
  multi = eval {
    services.llama-chat.accelerator = "igpu";
    services.llama-chat.slots = 4;
    services.llama-chat.kvCacheType = "q8_0";
  };
  multiSingle = eval {
    services.llama-chat.accelerator = "igpu";
    services.llama-chat.slots = 4;
    services.llama-chat.router.enable = false;
  };
  singleDefault = eval { services.llama-chat.router.enable = false; };
  multiExtra = eval {
    services.llama-chat.accelerator = "igpu";
    services.llama-chat.slots = 4;
    services.llama-chat.router.models."bonsai-2.5-27b-q2_0" = {
      path = "/data/models/x.gguf";
      ctxSize = 32768;
    };
  };

  igpuUnit = igpu.systemd.services.llama-chat;
  cpuUnit = cpu.systemd.services.llama-chat;

  igpuExec = igpuUnit.serviceConfig.ExecStart;
  cpuExec = cpuUnit.serviceConfig.ExecStart;
  noneModeExec = noneMode.systemd.services.llama-chat.serviceConfig.ExecStart;
  multiExec = multi.systemd.services.llama-chat.serviceConfig.ExecStart;
  multiSingleExec = multiSingle.systemd.services.llama-chat.serviceConfig.ExecStart;
  singleDefaultExec = singleDefault.systemd.services.llama-chat.serviceConfig.ExecStart;

  # The slot pins compare against what the options must produce (slots x
  # ctxSize read back from the same eval; slots count on the iGPU only), not
  # against literals: a brain swap that moves ctxSize's default has to trip
  # presetCheck's context pin with its own marker, not these.
  slotContext =
    cfg:
    toString (
      (if cfg.services.llama-chat.accelerator == "igpu" then cfg.services.llama-chat.slots else 1)
      * cfg.services.llama-chat.ctxSize
    );

  # harden derives MemoryHigh as 80% of MemoryMax; under loadMode "mmap" the
  # page cache the loader pulls through the mapping is charged to the unit
  # and can reach the brain's file size.
  memoryMaxG = lib.toInt (lib.removeSuffix "G" igpuUnit.serviceConfig.MemoryMax);

  hasAllow =
    sc: needle: builtins.any (entry: lib.hasPrefix needle (toString entry)) (sc.DeviceAllow or [ ]);

  cases = [
    {
      name = "igpu: ExecStart lost --gpu-layers";
      pass = lib.hasInfix " --gpu-layers all " igpuExec;
    }
    {
      name = "igpu: ExecStart lost the load mode (the default must spell it out, never ride on llama.cpp's auto)";
      pass = lib.hasInfix " --load-mode mmap " igpuExec;
    }
    {
      name = "igpu: the default mmap posture lost --lazy-mode on (the Qwen4 embedding table would be made resident: the whole 43.65 GB file instead of 28.28 GB)";
      pass = lib.hasInfix " --lazy-mode on " igpuExec;
    }
    {
      name = "igpu: loadMode = none no longer renders --load-mode none";
      pass = lib.hasInfix " --load-mode none " (noneModeExec + " ");
    }
    {
      name = "igpu: loadMode = none still carries --lazy-mode (lazy reads require mmap)";
      pass = !(lib.hasInfix "--lazy-mode" noneModeExec);
    }
    {
      name = "igpu: MemoryMax no longer clears 80% of the brain's file size, so harden's MemoryHigh would throttle the mmap page-cache charge";
      pass = memoryMaxG * 80 / 100 >= 44;
    }
    {
      name = "igpu: ExecStart lost --parallel 1 --no-kv-unified (the default one-slot posture: the explicit count is what keeps the unified KV cache off)";
      pass = lib.hasInfix " --parallel 1 --no-kv-unified " (igpuExec + " ");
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
      pass =
        !(
          lib.hasInfix "--gpu-layers" cpuExec
          || lib.hasInfix "--load-mode" cpuExec
          || lib.hasInfix "--lazy-mode" cpuExec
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
    {
      name = "slots: router ExecStart does not carry --parallel N --no-kv-unified for N above 1";
      pass = lib.hasInfix " --parallel ${toString multi.services.llama-chat.slots} --no-kv-unified " (
        multiExec + " "
      );
    }
    {
      name = "slots: single-model context is not slots x ctxSize";
      pass = lib.hasInfix " --ctx-size ${slotContext multiSingle} " (multiSingleExec + " ");
    }
    {
      name = "cpu: the default single-model command line gained --parallel or --kv-unified, or its context is not slots x ctxSize";
      pass =
        !(lib.hasInfix "--parallel" singleDefaultExec || lib.hasInfix "--kv-unified" singleDefaultExec)
        && lib.hasInfix " --ctx-size ${slotContext singleDefault} " (singleDefaultExec + " ");
    }
    {
      name = "cpu: ExecStart gained --parallel or --kv-unified (slots is igpu-only; cpu must stay the old unit)";
      pass = !(lib.hasInfix "--parallel" cpuExec || lib.hasInfix "--kv-unified" cpuExec);
    }
    # The crush thinking lens (2026-12-13): crush puts `reasoning_effort` on
    # the wire only for a model record that declares reasoning levels, so the
    # levels and the default effort are what make Qwen4 think in crush. They
    # are the brain's own (its chat template's reasoning_effort values); a
    # brain swap moves these pins with the template.
    {
      name = "thinking lens: the brain's effort levels are no longer low, high, xhigh (the Qwen4 template's reasoning_effort values)";
      pass =
        igpu.services.llama-chat.reasoningEfforts == [
          "low"
          "high"
          "xhigh"
        ];
    }
    {
      name = "thinking lens: the lens's default effort is no longer high";
      pass = igpu.services.llama-chat.reasoningEffort == "high";
    }
    {
      name = "thinking lens: a default effort outside the brain's levels is no longer caught by an assertion";
      pass = lib.any (a: !a.assertion) (eval { services.llama-chat.reasoningEffort = "max"; }).assertions;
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

  # Artifact-level pins for the generated router preset — the brain's
  # contract as the real INI file renders it (eval values cannot read the
  # file). The id and the path are pinned as LITERALS on purpose: a brain
  # swap touches modelPath and alias together with the consumers' fallback
  # literals, scripts/bench-cold-load.sh's fallback and the llamachat
  # negative legs, and it must land here too, so a half swap (new weights
  # under the old id, or the reverse) stops at this build.
  # The INI the unit runs is written at start: ExecStartPre copies the store
  # TEMPLATE (below) to /run/llama-chat/models.ini and adds each model's
  # projector there (lib/llama-mmproj.nix), so the pins read the template,
  # the file that script copies. The ExecStart strings go into the builder as
  # files (context and all), so the scripts and the template are inputs of
  # this build and the template's path is read off the very line the unit
  # runs. builtins.match cannot do that: it returns a context-free string, and
  # the first version of this check grepped an unbuilt path.
  presetCheck =
    pkgs.runCommand "llama-chat-preset-ini-check"
      {
        passAsFile = [
          "execStart"
          "execStartPre"
        ];
        execStart = igpuExec;
        execStartPre = igpuUnit.serviceConfig.ExecStartPre;
        # The hard-coded copies of the brain's id and path outside the module.
        # (Bash reads `$paperless-gpt` as `$paperless` + "-gpt", so the
        # attribute names carry no hyphen.)
        paperlessGpt = ../modules/nixos/services/paperless-gpt.nix;
        paperlessTriage = ../modules/nixos/services/paperless-triage.nix;
        benchColdLoad = ../scripts/bench-cold-load.sh;
      }
      ''
        fail() { echo "llama-chat preset check FAILED: $1"; exit 1; }
        ini=$(sed -n 's/^cp -- \([^ ]*\) "\$work"$/\1/p' "$(head -1 "$execStartPrePath" | cut -d' ' -f1)" | head -1)
        [ -n "$ini" ] || fail "the router's ExecStartPre names no preset template"
        grep -qF -- '--models-preset /run/llama-chat/models.ini' "$execStartPath" || fail "the router no longer loads the preset its ExecStartPre writes"
        [ -r "$ini" ] || fail "the preset file is unreadable: $ini"
        section=$(sed -n 's/^\[\([^*][^]]*\)\]$/\1/p' "$ini" | head -1)
        model=$(sed -n 's/^model = //p' "$ini" | head -1)
        ctx=$(sed -n 's/^c = //p' "$ini" | head -1)
        [ "$section" = "qwen4-35b-a3b-uncensored" ] || fail "the default brain id is '$section', not qwen4-35b-a3b-uncensored: a brain swap lands modelPath and alias together"
        case "$model" in
          */Qwen4-35B-A3B-Uncensored-AD-Q5_K_M-00001-of-00002.gguf) ;;
          *) fail "the default brain path is '$model', not shard 1 of Qwen4-35B-A3B-Uncensored-AD-Q5_K_M" ;;
        esac
        [ "$ctx" -ge 65536 ] || fail "the primary context is '$ctx', below the 64k gate (docs/services/llama-chat.md)"
        grep -qF 'chat-template-kwargs = {"enable_thinking":false}' "$ini" || fail "thinking is no longer off server-side"
        for f in "$paperlessGpt" "$paperlessTriage"; do
          grep -qF 'config.services.llama-chat.alias or "qwen4-35b-a3b-uncensored"' "$f" \
            || fail "$(basename "$f") no longer falls back to the brain's id qwen4-35b-a3b-uncensored: a brain swap moves every hard-coded id with the alias"
        done
        grep -qF 'Qwen4-35B-A3B-Uncensored-AD-Q5_K_M-00001-of-00002.gguf' "$benchColdLoad" \
          || fail "scripts/bench-cold-load.sh no longer names the brain's shard 1 as its fallback model"
        touch $out
      '';

  # Artifact-level pins for the slot rendering in the generated presets, read
  # the same way as presetCheck reads the template (the ExecStartPre line
  # goes into the builder as a file). Without the unified KV cache the server context is
  # split over the slots, so a preset must carry slots x per-slot context or
  # every conversation gets ctxSize / slots tokens. The expected contexts are
  # read back from the evals, as above (all three run on the iGPU posture).
  slotsPresetCheck =
    let
      extraModel = multiExtra.services.llama-chat.router.models."bonsai-2.5-27b-q2_0";
    in
    pkgs.runCommand "llama-chat-slots-preset-check"
      {
        passAsFile = [
          "defaultPre"
          "multiPre"
          "multiExtraPre"
        ];
        defaultPre = igpuUnit.serviceConfig.ExecStartPre;
        multiPre = multi.systemd.services.llama-chat.serviceConfig.ExecStartPre;
        multiExtraPre = multiExtra.systemd.services.llama-chat.serviceConfig.ExecStartPre;
        defaultContext = slotContext igpu;
        multiContext = slotContext multi;
        extraContext = toString (multiExtra.services.llama-chat.slots * extraModel.ctxSize);
      }
      ''
        fail() { echo "llama-chat slots preset check FAILED: $1"; exit 1; }
        ini_of() { sed -n 's/^cp -- \([^ ]*\) "\$work"$/\1/p' "$(head -1 "$1" | cut -d' ' -f1)" | head -1; }
        context_lines() { awk '/^\[/{s=$0} /^c = /{print s" "$0}' "$1"; }
        # grep -c exits 1 on zero matches; the builder runs under set -e.
        count() { grep -cxF "c = $1" "$2" || true; }
        ini=$(ini_of "$defaultPrePath")
        [ -r "$ini" ] || fail "no readable preset for the default posture"
        context_lines "$ini" | sed 's/^\[.*\]/[default]/' | grep -qxF "[default] c = $defaultContext" \
          || fail "the default preset's primary context is not slots x ctxSize (expected $defaultContext)"
        ini=$(ini_of "$multiPrePath")
        [ -r "$ini" ] || fail "no readable preset for the multi-slot posture"
        n=$(count "$multiContext" "$ini")
        [ "$n" -eq 1 ] || fail "the multi preset's primary context is not slots x ctxSize (expected $multiContext, found $n lines)"
        ini=$(ini_of "$multiExtraPrePath")
        [ -r "$ini" ] || fail "no readable preset for the multi-slot posture with a secondary model"
        context_lines "$ini" | grep -qxF "[bonsai-2.5-27b-q2_0] c = $extraContext" \
          || fail "the secondary model's context is not slots x ctxSize (expected $extraContext)"
        n=$(count "$multiContext" "$ini")
        [ "$n" -eq 1 ] || fail "the multi preset's primary context is not slots x ctxSize with a secondary model (expected $multiContext, found $n lines)"
        touch $out
      '';
  # The crush rc lines at the artifact level: the rendered text is what
  # crush parses at every session start, so the pins read the real strings.
  # The plain lens must carry no thinking field (the commit daemon and other
  # budget-bound turns run on it); the thinking lens must carry both fields
  # (crush sends `reasoning_effort` for a record with levels, and without the
  # enable_thinking extra body that field alone is an HTTP 500 on llama-chat:
  # it conflicts with the server's thinking-off default in Qwen4's template).
  # Both lenses name one served model id, so nothing is loaded twice.
  crushLensStub = {
    port = 8850;
    inherit (igpu.services.llama-chat)
      alias
      ctxSize
      reasoningEffort
      reasoningEfforts
      ;
  };
  crushLensRc = crushRcHelper crushLensStub;
  wantPlainProvider = "provider add llama-chat --type llamacpp --base-url \"http://127.0.0.1:8850/v1\" --discover-models false";
  wantPlainModel = "model add llama-chat/${crushLensStub.alias} --name \"Local llama.cpp (${crushLensStub.alias})\" --context-window ${toString crushLensStub.ctxSize} --default-max-tokens 8192";
  wantThinkingProvider = "provider add llama-chat-thinking --type llamacpp --base-url \"http://127.0.0.1:8850/v1\" --discover-models false --extra-body '{\"chat_template_kwargs\":{\"enable_thinking\":true}}'";
  wantThinkingModel = "model add llama-chat-thinking/${crushLensStub.alias} --name \"Local llama.cpp (${crushLensStub.alias}, thinking)\" --context-window ${toString crushLensStub.ctxSize} --default-max-tokens 8192 --thinking always --reasoning-effort ${crushLensStub.reasoningEffort} ${
    lib.concatMapStringsSep " " (level: "--reasoning-level ${level}") crushLensStub.reasoningEfforts
  }";
  wantMetered = ''
    provider add llama-chat --base-url "http://127.0.0.1:8107/v1/llama-chat" --api-key "$(cat /run/ai-meter-keys/crush)"
    provider add llama-chat-thinking --base-url "http://127.0.0.1:8107/v1/llama-chat" --api-key "$(cat /run/ai-meter-keys/crush)"'';
  crushLensCheck =
    pkgs.runCommand "llama-chat-crush-lens-check"
      {
        passAsFile = [
          "plain"
          "thinking"
          "metered"
          "wantMetered"
        ];
        inherit (crushLensRc) plain;
        inherit (crushLensRc) thinking;
        metered = crushLensRc.metered "" 8107;
        inherit
          wantPlainProvider
          wantPlainModel
          wantThinkingProvider
          wantThinkingModel
          wantMetered
          ;
      }
      ''
        fail() { echo "llama-chat crush lens check FAILED: $1"; exit 1; }
        [ "$(wc -l <"$plainPath")" -eq 2 ] || fail "the plain lens is no longer exactly two rc lines"
        # Before the exact-line pins: a thinking field on the plain lens is the
        # failure worth naming, and it also changes the model line.
        if grep -qE -- '--reasoning|--thinking|extra-body' "$plainPath"; then
          fail "the plain lens carries a thinking field: budget-bound turns would think"
        fi
        grep -qxF -- "$wantPlainProvider" "$plainPath" || fail "the plain lens provider line changed (direct URL, --discover-models false)"
        grep -qxF -- "$wantPlainModel" "$plainPath" || fail "the plain lens model line changed"
        [ "$(wc -l <"$thinkingPath")" -eq 2 ] || fail "the thinking lens is no longer exactly two rc lines"
        grep -qxF -- "$wantThinkingProvider" "$thinkingPath" || fail "the thinking lens no longer lifts the server's thinking default (the enable_thinking extra body)"
        grep -qxF -- "$wantThinkingModel" "$thinkingPath" || fail "the thinking lens model line changed (alias, thinking mode, levels or default effort)"
        [ "$(grep -c -- '--reasoning-level ' "$thinkingPath")" -eq 1 ] || fail "the thinking lens no longer lists the brain's levels on one model line"
        [ "$(wc -l <"$meteredPath")" -eq 2 ] || fail "the metered repoint is no longer exactly two rc lines (one per lens)"
        # Read both files through $(cat): the comparison ignores a trailing newline.
        [ "$(cat "$wantMeteredPath")" = "$(cat "$meteredPath")" ] || fail "the metered repoint changed: both lenses must ride the one llama-chat upstream (want $wantMeteredPath, got $meteredPath)"
        touch $out
      '';
in
if broken == [ ] then
  pkgs.runCommand "llama-chat-accelerator-render-test" { } ''
    # Naming the artifact checks makes them inputs of this build; `:` keeps
    # their store paths from being executed as commands.
    : ${gatePolicyCheck} ${presetCheck} ${slotsPresetCheck} ${crushLensCheck}
    touch $out
  ''
else
  pkgs.runCommand "llama-chat-accelerator-render-test" { } ''
    echo "llama-chat accelerator render test FAILED for: ${lib.concatStringsSep ", " broken}"
    exit 1
  ''
