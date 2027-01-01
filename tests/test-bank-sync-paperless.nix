# Pure-eval regression test for the bank-sync Paperless-ngx archival wiring
# in modules/nixos/services/bank-sync.nix (2026-09-13). No VM.
#
# Same rationale as test-inboxclean-paperless.nix: the full evo-x2 config
# carries the assertions-poison, so the wrapper is evaluated against stubs.
#
#   1. paperlessArchive.enable=true: the oneshot carries the daemon env
#      (Wise key) + the runtime-minted tmpfs token file + the optional SCA
#      drop-in, runs as the bank-sync user against the shared DB, is
#      mount-gated on dataDir, and derives the paperless URL from the port
#      registry. The token MINT unit exists: idempotent drf_create_token,
#      oneshot, paperless-user identity, tmpfs RuntimeDirectory, root
#      ExecStartPost handover, ordered before the archival oneshot.
#   2. The timer exists and fires after the canary window (Sun 03:00).
#   3. Default (enable=false): neither unit nor timer exists — the mint
#      never runs, nothing touches the paperless DB.
#   4. bank-sync.enable=false: nothing exists at all.
#   5. Enabling archival with paperless disabled fails the coupling
#      assertion (the mint needs the paperless DB).
#   6. (2026-12-20) The Qonto import is timer-driven, never a job of the
#      switch transaction: the timer is wanted by timers.target, the unit
#      by the timer alone, and it opens the database only through its gate
#      (the stamp ExecCondition, the wait for bank-sync.service, the stamp
#      ExecStartPost). The stage copy stays in the boot transaction.
#   7. (2026-12-30) Mercury transaction attachments: a second oneshot on
#      the SAME weekly timer, ordered after the Wise run, requiring only
#      the token mint; absent whenever the Wise units are absent.
#   8. (2027-01-01) The dashboard reads the archive for the documents an
#     owner linked to a transaction (bank-sync ADR-032): its unit carries
#     the archive's API address (from the port registry), the public vHost
#     for the page's anchors, and the minted token file (a missing file
#     never stops it), ordered after the mint, and none of that while the
#     archive is off. A host that names no domain (the null default)
#     gets no public address and keeps the API one (a third leg).
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;
  # The module file is a flake-parts wrapper taking `inputs` (the
  # services.bank-sync.package mkDefault references inputs.bank-sync; 2026-10-05).
  bankSyncWrapper =
    ((import ../modules/nixos/services/bank-sync.nix) { inherit inputs; }).flake.nixosModules.bank-sync;

  # Stub for the UPSTREAM bank-sync module's options (the wrapper reads
  # enable/package/dataDir and sets addr/wiseApiKeyFile/mercuryApiKeyFile/
  # encryptionKeyFile/legalEntities — mercury rides the same shared env file,
  # empty until the owner token lands).
  upstreamStub = _: {
    options.services.bank-sync = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
      };
      package = lib.mkOption { type = lib.types.package; };
      addr = lib.mkOption {
        type = lib.types.str;
        default = "127.0.0.1:8097";
      };
      provider = lib.mkOption {
        type = lib.types.str;
        default = "wise";
      };
      dataDir = lib.mkOption {
        type = lib.types.path;
        default = "/var/lib/bank-sync";
      };
      wiseApiKeyFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
      };
      mercuryApiKeyFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
      };
      encryptionKeyFile = lib.mkOption {
        type = lib.types.nullOr lib.types.path;
        default = null;
      };
      legalEntities = lib.mkOption {
        type = lib.types.listOf lib.types.attrs;
        default = [ ];
      };
    };
  };

  # sops-nix stub: the wrapper reads templates."<name>".path.
  # NOTE: services.paperless.* needs NO stub — nixpkgs' module-list imports
  # misc/paperless.nix in every nixosSystem (config gated on enable), so
  # user/manage/dataDir/enable come with real options and safe defaults.
  sopsStub = { lib, ... }: {
    options.sops.templates = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options.path = lib.mkOption { type = lib.types.path; };
        }
      );
    };
    config.sops.templates = {
      "bank-sync-env".path = "/run/secrets/rendered/bank-sync-env";
    };
  };

  stubPackage =
    pkgs.runCommand "bank-sync-stub"
      {
        meta.mainProgram = "bank-sync";
      }
      ''
        mkdir -p $out/bin
        touch $out/bin/bank-sync
      '';

  base = [
    bankSyncWrapper
    upstreamStub
    sopsStub
    {
      services.bank-sync = {
        enable = true;
        package = stubPackage;
        dataDir = "/mnt/pool/services/bank-sync";
      };
      # nixpkgs assigns paperless.manage (read-only) only when the service
      # is enabled — enabling it here mirrors evo-x2 and makes the mint's
      # manage reference resolvable. The REAL package is required: the
      # option's apply overrides tesseract5 on it (a runCommand stub has no
      # .override). Pure eval — this test never builds the system closure,
      # so the package is evaluated, not realized.
      services.paperless.enable = true;
      services.paperless.package = pkgs.paperless-ngx;
      # The dashboard's anchors name the public vHost of the archive, which
      # the module spells from the host's domain (null in nixpkgs' default).
      networking.domain = "home.lan";
    }
  ];

  eval =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = base ++ extra;
    }).config;

  archivalOn = eval [ { services.bank-sync.paperlessArchive.enable = true; } ];
  archivalProofs = eval [
    {
      services.bank-sync.paperlessArchive.enable = true;
      services.bank-sync.paperlessArchive.proofs = true;
    }
  ];
  archivalOff = eval [ { } ];
  archivalNoDomain = eval [
    {
      networking.domain = lib.mkForce null;
      services.bank-sync.paperlessArchive.enable = true;
    }
  ];
  serviceOff = eval [ { services.bank-sync.enable = lib.mkForce false; } ];
  archivalPaperlessOff = eval [
    {
      services.bank-sync.paperlessArchive.enable = lib.mkForce true;
      services.paperless.enable = lib.mkForce false;
    }
  ];

  oneshot = archivalOn.systemd.services.bank-sync-paperless;
  envFiles = oneshot.serviceConfig.EnvironmentFile;
  mint = archivalOn.systemd.services.bank-sync-paperless-token;
  mercuryOneshot = archivalOn.systemd.services.bank-sync-paperless-mercury;

  # 6: the Qonto import's wiring (the gate script itself is driven by
  # scripts/test-bank-sync-qonto-import-gate.sh; this pins that the unit
  # stands behind it).
  qontoImport = archivalOn.systemd.services.bank-sync-qonto-import;
  qontoTimer = archivalOn.systemd.timers.bank-sync-qonto-import;
  qontoStage = archivalOn.systemd.services.bank-sync-qonto-stage;
  qontoStageNames = "technologies_gmbh.csv holding_gmbh.csv technologies_gmbh_full_2025-02-24.csv holding_gmbh_full_2025-02-24.csv";
  qontoGateExe = builtins.head (lib.splitString " check " qontoImport.serviceConfig.ExecCondition);

  cases = [
    {
      # The SCA token.env drop-in was RETIRED with the poison law
      # (f129d9ba9: the 2-month-old stale token cost ~6,300 unapprovable
      # transactions) — this leg now asserts its ABSENCE so it can never
      # silently return.
      name = "oneshot-carries-daemon-env-minted-token-sca-dropin-retired";
      pass =
        builtins.elem "/run/secrets/rendered/bank-sync-env" envFiles
        && builtins.elem "/run/bank-sync-paperless/env" envFiles
        && !(builtins.elem "-/var/lib/bank-sync-sca/token.env" envFiles)
        && !(builtins.elem "/run/secrets/rendered/bank-sync-paperless-env" envFiles);
    }
    {
      name = "archival-url-derived-from-port-registry";
      pass = builtins.any (
        e: e == "BANK_SYNC_PAPERLESS_URL=http://127.0.0.1:2892"
      ) oneshot.serviceConfig.Environment;
    }
    {
      name = "mint-unit-exists-and-is-idempotent-oneshot";
      pass =
        mint.serviceConfig.Type == "oneshot"
        && lib.hasInfix "drf_create_token admin" mint.script
        && lib.hasInfix "paperless-manage" mint.script
        && lib.hasInfix "[0-9a-f]{40}" mint.script;
    }
    {
      name = "mint-runs-as-paperless-user-with-datarite-access";
      pass =
        mint.serviceConfig.User == "paperless"
        && builtins.elem "/var/lib/paperless" mint.serviceConfig.ReadWritePaths
        && mint.unitConfig.RequiresMountsFor == [ "/var/lib/paperless" ];
    }
    {
      name = "mint-token-lives-in-tmpfs-only-with-root-handover";
      pass =
        lib.hasInfix "/run/bank-sync-paperless/env" mint.script
        && lib.hasSuffix "bank-sync-paperless-token-chown" mint.serviceConfig.ExecStartPost
        && lib.hasPrefix "+" mint.serviceConfig.ExecStartPost
        # Without Preserve the runtime dir is deleted the moment the mint
        # oneshot deactivates — before the archival unit reads its env file.
        && mint.serviceConfig.RuntimeDirectoryPreserve == true;
    }
    {
      name = "archival-requires-and-orders-after-the-mint";
      pass =
        builtins.elem "bank-sync-paperless-token.service" oneshot.requires
        && builtins.elem "bank-sync-paperless-token.service" oneshot.after;
    }
    {
      name = "oneshot-runs-as-bank-sync-user";
      pass = oneshot.serviceConfig.User == "bank-sync" && oneshot.serviceConfig.Group == "bank-sync";
    }
    {
      name = "oneshot-points-at-shared-db";
      pass = builtins.any (
        e: lib.hasPrefix "BANK_SYNC_DATABASE_PATH=/mnt/pool/services/bank-sync" e
      ) oneshot.serviceConfig.Environment;
    }
    {
      name = "oneshot-mount-gated-on-datadir";
      pass = oneshot.unitConfig.RequiresMountsFor == [ "/mnt/pool/services/bank-sync" ];
    }
    {
      name = "oneshot-archives-receipts";
      pass = lib.hasInfix "paperless --receipts" oneshot.serviceConfig.ExecStart;
    }
    {
      name = "oneshot-archives-no-proofs-by-default";
      pass = !(lib.hasInfix "--mt103" oneshot.serviceConfig.ExecStart);
    }
    {
      name = "oneshot-archives-proofs-when-enabled";
      pass = lib.hasSuffix "paperless --receipts --mt103" (
        archivalProofs.systemd.services.bank-sync-paperless.serviceConfig.ExecStart
      );
    }
    {
      name = "timer-fires-sunday-0300";
      pass =
        archivalOn.systemd.timers.bank-sync-paperless.timerConfig.OnCalendar == "Sun *-*-* 03:00:00"
        && archivalOn.systemd.timers.bank-sync-paperless.timerConfig.Persistent;
    }
    {
      # 7 (2026-12-30): Mercury transaction attachments ride the same timer.
      name = "mercury-attachments-unit-runs-receipts-on-the-weekly-timer";
      pass =
        lib.hasSuffix "paperless --provider mercury --receipts" mercuryOneshot.serviceConfig.ExecStart
        && builtins.elem "bank-sync-paperless.timer" archivalOn.systemd.services.bank-sync-paperless-mercury.wantedBy
        && builtins.elem "bank-sync-paperless.service" archivalOn.systemd.services.bank-sync-paperless-mercury.after
        && builtins.elem "bank-sync-paperless-token.service" archivalOn.systemd.services.bank-sync-paperless-mercury.requires
        && !(builtins.elem "bank-sync-paperless.service" archivalOn.systemd.services.bank-sync-paperless-mercury.requires)
        && builtins.elem "/run/bank-sync-paperless/env" archivalOn.systemd.services.bank-sync-paperless-mercury.serviceConfig.EnvironmentFile
        && archivalOn.systemd.services.bank-sync-paperless-mercury.serviceConfig.User == "bank-sync"
        && archivalOn.systemd.services.bank-sync-paperless-mercury.serviceConfig.TimeoutStartSec == "6h";
    }
    {
      name = "default-off-no-units";
      pass =
        !(archivalOff.systemd.services ? "bank-sync-paperless")
        && !(archivalOff.systemd.services ? "bank-sync-paperless-token")
        && !(archivalOff.systemd.timers ? "bank-sync-paperless")
        && !(archivalOff.systemd.services ? "bank-sync-paperless-mercury");
    }
    {
      name = "service-disabled-no-units";
      pass =
        !(serviceOff.systemd.services ? "bank-sync-paperless")
        && !(serviceOff.systemd.services ? "bank-sync-paperless-token")
        && !(serviceOff.systemd.timers ? "bank-sync-paperless")
        && !(serviceOff.systemd.services ? "bank-sync-paperless-mercury");
    }
    {
      name = "archival-with-paperless-disabled-gates-units-and-fails-assertion";
      pass =
        builtins.any (a: !a.assertion) archivalPaperlessOff.assertions
        && !(archivalPaperlessOff.systemd.services ? "bank-sync-paperless")
        && !(archivalPaperlessOff.systemd.services ? "bank-sync-paperless-token")
        && !(archivalPaperlessOff.systemd.timers ? "bank-sync-paperless")
        && !(archivalPaperlessOff.systemd.services ? "bank-sync-paperless-mercury");
    }
    {
      # The import used to sit in multi-user.target's want set, so every
      # switch started it beside the restarting daemon (SQLITE_BUSY on the
      # second file, 2026-12-19 23:43; 16 min until its timeout while the
      # 03:06 activation of 2026-12-20 waited).
      name = "qonto-import-is-timer-driven-never-in-the-switch-transaction";
      pass =
        qontoImport.wantedBy == [ "bank-sync-qonto-import.timer" ]
        && !(builtins.elem "multi-user.target" qontoImport.wantedBy)
        && qontoTimer.wantedBy == [ "timers.target" ]
        && qontoTimer.timerConfig.OnBootSec == "15min"
        && qontoTimer.timerConfig.OnCalendar == "*-*-* 07:00:00"
        && !(qontoTimer.timerConfig ? Persistent);
    }
    {
      # The import never pulls the daemon in, is ordered after it, and
      # reaches the database only through the gate: the ExecCondition (the
      # stamp, then the wait for bank-sync.service) and the stamp-writing
      # ExecStartPost are the same program over the same stage dir and the
      # same four files, or a stamp would not skip what it recorded.
      name = "qonto-import-gated-by-stamp-and-daemon-readiness";
      pass =
        !(builtins.elem "bank-sync.service" qontoImport.wants)
        && builtins.elem "bank-sync.service" qontoImport.after
        && lib.hasInfix "bank-sync-qonto-import-gate/bin/bank-sync-qonto-import-gate" qontoGateExe
        && lib.hasSuffix " check /mnt/pool/services/bank-sync/qonto-import 300 ${qontoStageNames}" qontoImport.serviceConfig.ExecCondition
        && lib.hasPrefix qontoGateExe qontoImport.serviceConfig.ExecStartPost
        && lib.hasSuffix " stamp /mnt/pool/services/bank-sync/qonto-import ${qontoStageNames}" qontoImport.serviceConfig.ExecStartPost;
    }
    {
      # The stage copy stays in the boot transaction: a cheap root copy
      # that makes the CSVs bank-sync-readable, and the import's
      # ConditionPathExists names its files. It also hands the stage
      # directory to the import's user, whose ExecStartPost writes the
      # stamp there (the first timer run, 2026-12-20, failed on a
      # root-owned directory).
      name = "qonto-stage-still-runs-in-the-boot-transaction";
      pass =
        builtins.elem "multi-user.target" qontoStage.wantedBy
        && builtins.elem "bank-sync-qonto-import.service" qontoStage.before
        && lib.hasInfix "chown bank-sync:bank-sync " qontoStage.script
        && lib.hasInfix "chmod 0750 " qontoStage.script;
    }
    {
      # The dashboard reads the archive for the documents an owner linked to
      # a transaction (bank-sync ADR-032) only while its archive is
      # configured: the unit carries the address and the minted token,
      # ordered after the mint, and a missing file never stops the
      # dashboard (the leading dash).
      name = "dashboard-reads-the-archive-with-the-minted-token";
      pass =
        let
          unit = archivalOn.systemd.services.bank-sync;
          files = unit.serviceConfig.EnvironmentFile or [ ];
        in
        builtins.elem "-/run/bank-sync-paperless/env" files
        && builtins.elem "BANK_SYNC_PAPERLESS_URL=http://127.0.0.1:2892" (
          unit.serviceConfig.Environment or [ ]
        )
        && builtins.elem "BANK_SYNC_PAPERLESS_PUBLIC_URL=https://paperless.home.lan" (
          unit.serviceConfig.Environment or [ ]
        )
        && builtins.elem "bank-sync-paperless-token.service" unit.after
        && builtins.elem "bank-sync-paperless-token.service" unit.wants;
    }
    {
      name = "dashboard-without-the-archive-carries-no-archive-access";
      pass =
        let
          unit = archivalOff.systemd.services.bank-sync;
        in
        !(builtins.any (f: lib.removePrefix "-" f == "/run/bank-sync-paperless/env") (
          unit.serviceConfig.EnvironmentFile or [ ]
        ))
        && !(builtins.any (e: lib.hasPrefix "BANK_SYNC_PAPERLESS_URL=" e) (
          unit.serviceConfig.Environment or [ ]
        ))
        && !(builtins.any (e: lib.hasPrefix "BANK_SYNC_PAPERLESS_PUBLIC_URL=" e) (
          unit.serviceConfig.Environment or [ ]
        ))
        && !(builtins.elem "bank-sync-paperless-token.service" unit.after);
    }
    {
      # A host that names no domain (nixpkgs' default, null) gets no public
      # address and keeps the API one: the module reads the default without
      # coercing it.
      name = "dashboard-without-a-domain-keeps-the-api-address-alone";
      pass =
        let
          unit = archivalNoDomain.systemd.services.bank-sync;
        in
        builtins.elem "BANK_SYNC_PAPERLESS_URL=http://127.0.0.1:2892" (
          unit.serviceConfig.Environment or [ ]
        )
        && !(builtins.any (e: lib.hasPrefix "BANK_SYNC_PAPERLESS_PUBLIC_URL=" e) (
          unit.serviceConfig.Environment or [ ]
        ));
    }
  ];

  broken = map (c: c.name) (builtins.filter (c: !c.pass) cases);
in
if broken == [ ] then
  pkgs.runCommand "bank-sync-paperless-test" { } "touch $out"
else
  throw "bank-sync-paperless test failures: ${lib.concatStringsSep ", " broken}"
