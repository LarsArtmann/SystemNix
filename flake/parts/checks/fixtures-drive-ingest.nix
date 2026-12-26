# Behavioral fixtures for the Drive → Paperless ingest pipeline and the
# google-sync go-live config gate. Both eval ISOLATED nixosSystem configs
# (module under test + nixpkgs paperless + mock-sops) — independent of the
# evo-x2 graph so a broken toplevel never masks module regressions (the
# 2026-10-06 test-paperless-gpt whole-tree lesson).
{ inputs, root, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      ...
    }:
    {
      checks = {
        drive-ingest-fixture =
          let
            paperlessModule = "${inputs.nixpkgs}/nixos/modules/services/misc/paperless.nix";

            mkIngestEval =
              extraConfig:
              inputs.nixpkgs.lib.nixosSystem {
                system = "x86_64-linux";
                modules = [
                  inputs.self.nixosModules.drive-paperless
                  # our immich module: declares services.immich.apiKeys, the
                  # option drive-paperless references when ingestImages is on
                  # (converger consolidation 2026-11-16). enable stays false
                  # here — only the OPTION declaration is needed.
                  inputs.self.nixosModules.immich
                  inputs.self.nixosModules.backup-coordination
                  inputs.self.nixosModules.integration
                  paperlessModule
                  {
                    services.paperless.enable = true;
                    services.drive-paperless = {
                      enable = true;
                      sources = [
                        {
                          path = "/mnt/pool/backups/google-drive";
                          correspondent = "Google Drive (private)";
                          tag = "gdrive";
                        }
                        {
                          path = "/mnt/pool/backups/google-drive-work";
                          correspondent = "Google Workspace";
                          tag = "gwork";
                        }
                      ];
                    };
                  }
                  extraConfig
                ];
              };

            main = mkIngestEval { };
            batch1 = mkIngestEval { services.drive-paperless.batchSize = 1; };
            cap1 = mkIngestEval { services.drive-paperless.maxFileSizeMB = 1; };

            immichModule = "${inputs.nixpkgs}/nixos/modules/services/web-apps/immich.nix";
            imagesEval = inputs.nixpkgs.lib.nixosSystem {
              system = "x86_64-linux";
              modules = [
                inputs.self.nixosModules.drive-paperless
                inputs.self.nixosModules.backup-coordination
                inputs.self.nixosModules.integration
                paperlessModule
                immichModule
                # our immich module declares services.immich.apiKeys — the
                # option services.drive-paperless now defines its key through
                # (converger consolidation 2026-11-16). Its config activates
                # under services.immich.enable = true (same as on evo-x2).
                inputs.self.nixosModules.immich
                (root + "/tests/mock-sops.nix")
                {
                  services.paperless.enable = true;
                  services.immich.enable = true;
                  services.drive-paperless = {
                    enable = true;
                    ingestImages = true;
                    sources = [
                      {
                        path = "/mnt/pool/backups/google-drive";
                        correspondent = "Google Drive (private)";
                        tag = "gdrive";
                      }
                      {
                        path = "/mnt/pool/backups/google-drive-work";
                        correspondent = "Google Workspace";
                        tag = "gwork";
                      }
                      # THIRD source, hyphenated tag: the slug bash-identifier pin
                      {
                        path = "/mnt/pool/backups/google-drive-shared";
                        correspondent = "Google Drive (shared with me)";
                        tag = "gdrive-shared";
                      }
                    ];
                  };
                }
              ];
            };

            ingestMain = main.config.systemd.services.drive-paperless.serviceConfig.ExecStart;
            ingestBatch1 = batch1.config.systemd.services.drive-paperless.serviceConfig.ExecStart;
            ingestCap1 = cap1.config.systemd.services.drive-paperless.serviceConfig.ExecStart;
            ingestImages1 = imagesEval.config.systemd.services.drive-paperless.serviceConfig.ExecStart;

            # The module's immich assertion (ingestImages without
            # services.immich.enable): the images eval with Immich switched
            # off. Its failed-assertion list must carry the message and its
            # system derivation must refuse to instantiate (the eval throws).
            immichOffEval = imagesEval.extendModules {
              modules = [ { services.immich.enable = lib.mkForce false; } ];
            };
            immichOffFailures = map (a: a.message) (
              lib.filter (a: !a.assertion) immichOffEval.config.assertions
            );
            immichOffThrows = !(builtins.tryEval immichOffEval.config.system.build.toplevel.drvPath).success;
            # The images configuration instantiates as a system (a valid
            # configuration: every assertion holds). NixOS checks the
            # assertions where the toplevel is asked for, so this is the pin
            # an eval with Immich switched off trips.
            imagesToplevelDrv = imagesEval.config.system.build.toplevel.drvPath;

            # The google-sync go-live gate: ExecStartPre config-check binary
            # out of an isolated enabled eval (mock-sops supplies the secret
            # path; backup-coordination is co-imported because google-sync
            # registers its freshness row unguarded).
            gsEval = inputs.nixpkgs.lib.nixosSystem {
              system = "x86_64-linux";
              modules = [
                inputs.self.nixosModules.google-sync
                inputs.self.nixosModules.backup-coordination
                inputs.self.nixosModules.integration
                (root + "/tests/mock-sops.nix")
                {
                  services.google-sync.enable = true;
                  sops.secrets.google_sync_rclone_config = { };
                }
              ];
            };
            gsConfigCheck =
              lib.findFirst (e: lib.hasInfix "google-sync-config-check" e)
                (throw "google-sync ExecStartPre carries no config-check")
                gsEval.config.systemd.services.google-sync.serviceConfig.ExecStartPre;

            evalPins =
              let
                svc = main.config.systemd.services.drive-paperless;
                token = main.config.systemd.services.drive-paperless-token;
                timer = main.config.systemd.timers.drive-paperless;
                imgSvc = imagesEval.config.systemd.services.drive-paperless;
              in
              ''
                echo "${
                  lib.concatMapStringsSep " " (e: if lib.hasInfix "drive-paperless" e then e else "") svc.after
                }" | grep -q "drive-paperless-token.service" || {
                  echo "FAIL: ingest unit not ordered after the token mint" >&2; exit 1; }
                echo "${toString svc.requires}" | grep -q "drive-paperless-token" || {
                  echo "FAIL: ingest unit must require the token mint" >&2; exit 1; }
                echo "${toString svc.unitConfig.RequiresMountsFor}" \
                  | grep -q "/mnt/pool/backups/google-drive-work" || {
                  echo "FAIL: RequiresMountsFor must gate every source path" >&2; exit 1; }
                echo "${lib.concatStringsSep " " svc.serviceConfig.Environment}" \
                  | grep -q "DRIVE_PAPERLESS_URL=http://127.0.0.1:2892" || {
                  echo "FAIL: URL must derive from ports.nix (paperless=2892)" >&2; exit 1; }
                [ "${svc.serviceConfig.User}" = "drive-paperless" ] || {
                  echo "FAIL: dedicated system user expected" >&2; exit 1; }
                [ "${svc.serviceConfig.StateDirectory}" = "drive-paperless" ] || {
                  echo "FAIL: StateDirectory must exist — without it the first live run dies at mkdir against root-owned /var/lib (self-review §d.1)" >&2; exit 1; }
                [ "${timer.timerConfig.OnCalendar}" = "hourly" ] || {
                  echo "FAIL: timer expected hourly" >&2; exit 1; }
                [ "${lib.boolToString timer.timerConfig.Persistent}" = "true" ] || {
                  echo "FAIL: timer must catch up (Persistent)" >&2; exit 1; }
                echo "${toString token.serviceConfig.ExecStartPost}" \
                  | grep -q "^+.*drive-paperless-token-chown" || {
                  echo "FAIL: mint handover must run as root (+ prefix)" >&2; exit 1; }
                [ "${lib.boolToString token.serviceConfig.RuntimeDirectoryPreserve}" = "true" ] || {
                  echo "FAIL: mint RuntimeDirectory must survive until the ingest reads it" >&2; exit 1; }
                # images-variant pins: Immich env + secret + ordering
                echo "${lib.concatStringsSep " " imgSvc.serviceConfig.Environment}" \
                  | grep -q "IMMICH_URL=http://127.0.0.1:2283" || {
                  echo "FAIL: IMMICH_URL must derive from ports.nix (immich=2283)" >&2; exit 1; }
                echo "${toString imgSvc.serviceConfig.EnvironmentFile}" \
                  | grep -q "immich-api-keys/drive-paperless.env" || {
                  echo "FAIL: ingestImages must wire the converger Immich env file as EnvironmentFile" >&2; exit 1; }
                echo "${lib.concatMapStringsSep " " (e: if lib.hasInfix "immich" e then e else "") imgSvc.after}" \
                  | grep -q "immich-server.service" || {
                  echo "FAIL: images ingest must be ordered after immich-server" >&2; exit 1; }
                # slug pin: hyphenated tags must render valid bash identifiers
                grep -q "meta_gdrive_shared" ${ingestImages1} || {
                  echo "FAIL: gdrive-shared tag must slug to meta_gdrive_shared" >&2; exit 1; }
                grep -q "meta_gdrive-shared" ${ingestImages1} && {
                  echo "FAIL: raw hyphenated tag leaked into a bash identifier (bad substitution at runtime)" >&2; exit 1; }
                # the images configuration instantiates; the immich assertion:
                # ingestImages without services.immich.enable
                [ -n "${imagesToplevelDrv}" ] || {
                  echo "FAIL: the images configuration must instantiate as a system" >&2; exit 1; }
                [ "${lib.boolToString immichOffThrows}" = "true" ] || {
                  echo "FAIL: ingestImages without services.immich.enable must fail the eval assertion (the immich-off system derivation instantiated)" >&2; exit 1; }
                echo "${lib.concatStringsSep "\n" immichOffFailures}" \
                  | grep -q "ingestImages requires services.immich.enable" || {
                  echo "FAIL: ingestImages without services.immich.enable must fail the eval assertion (message not among: ${lib.concatStringsSep " | " immichOffFailures})" >&2; exit 1; }
              '';
          in
          pkgs.runCommand "drive-ingest-fixture"
            {
              nativeBuildInputs = with pkgs; [
                bash
                coreutils-full
                findutils
                gnugrep
                gnused
                gawk
                diffutils
                rclone
              ];
            }
            ''
              ${evalPins}
              bash ${root}/scripts/test-drive-paperless.sh \
                ${ingestMain} \
                ${ingestBatch1} \
                ${ingestCap1} \
                ${ingestImages1} \
                ${gsConfigCheck}
              touch $out
            '';
      };
    };
}
