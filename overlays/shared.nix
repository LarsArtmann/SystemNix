[
  (_final: prev: {
    # TEMPORARY compat shim (2026-09-17): nixpkgs removed go_1_25 /
    # buildGo125Module (EOL 2026-09-15), but sops-nix master (13616fff,
    # still HEAD upstream) builds sops-install-secrets with buildGo125Module
    # and is evaluated against consumer nixpkgs. Aliased to the go_1_26
    # builders until upstream sops-nix bumps. Drop after sops-nix > 13616fff.
    buildGo125Module = prev.buildGo126Module;
    go_1_25 = prev.go_1_26;

    # TEMPORARY compat shim (2026-11-29): nixpkgs 78cc855 makes
    # hardware.sane require passthru.saneBackendNames on every extra
    # backend, but its own brscan5 module still ships the package without
    # it, so hardware.sane.brscan5.enable failed every toplevel eval after
    # lock wave 642188bca. Same store path, one added attribute. Drop when
    # nixpkgs ships the passthru on brscan5.
    brscan5 = prev.brscan5 // {
      saneBackendNames = [ "brother5" ];
    };

    pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
      (_final: prev: {
        catppuccin = prev.catppuccin.overridePythonAttrs (_old: {
          pythonImportsCheck = [ ];
          doCheck = false;
        });
      })

      (_pythonFinal: pythonPrev: {
        # nixpkgs' django-polymorphic carries pytest-playwright in
        # nativeCheckInputs while DISABLING the playwright-dependent tests
        # — but its conftest.py UNCONDITIONALLY reads the plugin's
        # `--headed` option, so stripping the plugin alone makes pytest
        # INTERNALERROR at configure. The dep also drags playwright-python's
        # source FOD into every paperless build, and microsoft RE-TAGGED
        # v1.63.0 — cold fetches fail with a hash mismatch (live
        # 2026-09-17). Strip BOTH the dep and the check (paperless does not
        # need this leaf package's tests).
        # NOTE: overridePythonAttrs, NOT overrideAttrs — the python builder
        # folds nativeCheckInputs into the derivation before overrideAttrs
        # runs, so the stdenv-level override is a silent no-op here.
        # Drop when nixpkgs drops it or fixes the playwright pin.
        django-polymorphic = pythonPrev.django-polymorphic.overridePythonAttrs (old: {
          nativeCheckInputs = prev.lib.remove pythonPrev.pytest-playwright (old.nativeCheckInputs or [ ]);
          dontUsePytestCheck = true;
        });
      })
    ];

    catppuccin-gtk = prev.catppuccin-gtk.override {
      python3 = prev.python312;
    };

    # ecapture statically links libpcap.a; nixpkgs' default libpcap builds
    # the rdmasniff module in (--enable-rdma), whose ibv_* symbols have no
    # static counterpart and broke the link (2026-08-28: "undefined
    # reference to ibv_get_device_list"). A no-rdma libpcap matches the
    # static eBPF tool's needs. Drop once upstream picks a compatible pair.
    ecapture = prev.ecapture.override {
      libpcap = prev.libpcap.override { withRdma = false; };
    };
  })

  (_final: prev: {
    aw-watcher-utilization = prev.callPackage ../pkgs/aw-watcher-utilization.nix { };
    # IO-pressure + guard-trip admission gate for heavy maintenance (the
    # freeze #19/#20/#21 migrate-* class; btrfs-gc-guard delegates to it too).
    maintenance-entry-gate = prev.callPackage ../pkgs/maintenance-entry-gate.nix { };
    # Waiting twin for must-come-up services (socket-activated cold model
    # loads): waits out IO storms, never refuses (PARETO M10.3).
    psi-wait-gate = prev.callPackage ../pkgs/psi-wait-gate.nix { };
    # Boot-time WAIT-then-REFUSE barrier for post-crash resumable readers
    # (freeze-6 rule (a) automation; wired live 2026-11-05 after freezes
    # #47/#48 — the package sat unwired since 2026-10-17).
    post-crash-calm-gate = prev.callPackage ../pkgs/post-crash-calm-gate.nix { };
    # Exec gate for graphical user units: waits for a listening Wayland
    # socket, then execs the client (keepassxc.service; 2026-12-12).
    wayland-wait-gate = prev.callPackage ../pkgs/wayland-wait-gate.nix { };
    # Web apps served to OpenCloud via WEB_ASSET_APPS_PATH (JSON Viewer, Unzip).
    opencloud-web-apps = prev.callPackage ../pkgs/opencloud-web-apps.nix { };
  })

  (
    final: prev:
    let
      awPkgs =
        prev.qt6Packages.callPackage (prev.path + "/pkgs/applications/office/activitywatch/default.nix")
          {
            buildNpmPackage = args: prev.buildNpmPackage (args // { doCheck = false; });
          };
    in
    {
      inherit (awPkgs) aw-server-rust;
      activitywatch = prev.activitywatch.override {
        inherit (final) aw-server-rust;
      };
    }
  )

  (_final: prev: {
    jscpd = prev.callPackage ../pkgs/jscpd.nix { };
  })

  (_final: prev: {
    govalid = prev.callPackage ../pkgs/govalid.nix { };
  })

  (_final: prev: {
    # go-licenses must run from the go 1.27 generation on BOTH axes
    # (verified 2026-10-08; BuildFlow gotcha #188 class — an analyzer drives
    # a go of its own toolchain generation):
    #   buildGoModule bakes the binary's toolchain generation, AND
    #   go feeds package.nix's postInstall `--set GOROOT '${go}/share/go'`
    #     (upstream go-licenses#149 workaround). With only the builder
    #     overridden, a go1.27-built binary still reads the go1.26 std tree
    #     at runtime (env GOROOT beats the baked one) and FATALs identically
    #     with "package uuid is not in std".
    # Same one-way rule as pkgs/govalid.nix: build Go analyzers with the
    # NEWEST fleet toolchain (new reads old; old cannot read new). Drop the
    # whole block once nixpkgs' default go >= 1.27; if go_1_27 is removed
    # before that, alias forward like the sops-nix shim above.
    go-licenses = prev.go-licenses.override {
      buildGoModule = prev.buildGo127Module;
      go = prev.go_1_27;
    };
  })

  (_final: prev: {
    systemd-timer-monitor = prev.callPackage ../pkgs/systemd-timer-monitor.nix { };
  })

  (
    _final: prev:
    prev.lib.optionalAttrs prev.stdenv.hostPlatform.isLinux {
      openseo = prev.callPackage ../pkgs/openseo.nix { };
      fastflowlm = prev.callPackage ../pkgs/fastflowlm.nix { };
      gortex = prev.callPackage ../pkgs/gortex.nix { };
    }
  )

  (_final: prev: {
    # wyoming-piper (2026-12-16): the speech server of Home Assistant's
    # announcements advertises its whole 183-voice catalog as installed=True,
    # so the speaker-card TTS UI (and every client without an explicit voice)
    # defaults to the alphabetically-first en_GB voice (en_GB-alan-low)
    # instead of the one voice this deployment serves (en_GB-cori-high from
    # the Nix store). Each such request then ran a SYNCHRONOUS download
    # attempt inside the asyncio event loop — under an IO storm that blocked
    # the loop for ~80 s (2026-12-16 05:42 and 06:15, measured), starved the
    # accept queue (Recv-Q 18), failed the coordinator's info fetch and left
    # the tts.piper entity with no languages or voices — and finally dropped
    # the client connection without an Error event. The owner's 14 failing
    # attempts of 05:33-06:05 all trace to this. The patch (1) advertises
    # only voices whose files exist in --data-dir and (2) turns the download
    # attempt into an immediate VoiceNotFoundError. Drop when upstream
    # ships both behaviors.
    wyoming-piper = prev.wyoming-piper.overridePythonAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ../pkgs/wyoming-piper-advertise-provisioned.patch ];
      # The five tests below assert the behaviors this deployment turns
      # off on purpose: two download a voice through ensure_voice_exists
      # (the patch makes that an immediate VoiceNotFoundError) and three
      # expect catalog voices advertised from empty data dirs (the patch
      # advertises only installed voices). Everything else passes (55).
      disabledTests = (old.disabledTests or [ ]) ++ [
        "test_interrupted_voice_download_leaves_nothing"
        "test_completed_voice_download_is_written"
        "test_catalog_voices_hidden_without_phonemizer"
        "test_catalog_voices_shown_with_phonemizer"
        "test_chinese_is_never_filtered_by_language"
      ];
    });
  })
]
