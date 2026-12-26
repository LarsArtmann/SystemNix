# Pure-eval test for services.touchbase (modules/nixos/services/touchbase.nix,
# the host layer over inputs.touchbase's own NixOS module).
# No VM boot: assertions over the resolved config of minimal hosts built
# with lib.nixosSystem (the tests/test-infra-health.nix pattern). The real
# start of the daemon under its sandbox is tests/test-touchbase-vm.nix.
#
#   1. A dry run by default: the unit runs the daemon with --dry-run, behind
#      the arming gate, with the sender out of its environment (the secret
#      file), the database at one path, and no AI route on a host without
#      the proxy.
#   2. Armed on a host that cannot render the secret file is refused at eval.
#   3. With the sops module: the five secrets and the one template exist for
#      the service account and the unit reads the template.
#   4. With ai-meter: the client, its key file in the unit's EnvironmentFile,
#      the env key the mint writes, the loopback route to the local brain,
#      and the ordering after the mint.
#   5. The backup pair, as the database's owner, on its slot.
#   6. Disabled: no unit.
#   7. The built arming gate against fixture files: the dry run starts with
#      nothing, armed needs every value of both files, and names what is
#      missing.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;
  shared = import ./shared.nix lib;
  mod = shared.mod inputs;
  inherit ((import ../lib/default.nix lib)) ports;

  # The layer imports upstream's own module (the invoices-dashboard
  # pattern), so this one import brings the options, the account and the
  # unit of the daemon.
  layer =
    (import ../modules/nixos/services/touchbase.nix { inherit inputs; }).flake.nixosModules.touchbase;

  # The catalog entry is unconditional (ADR-008): a host importing the
  # module co-imports the catalog or fails loudly, as on every real host.
  base = [
    { system.stateVersion = "26.11"; }
    (mod "catalog.nix" "catalog")
    layer
  ];
  evalConfig =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = base ++ extra;
    }).config;

  on = {
    services.touchbase.enable = true;
  };

  # Stubs shaped like the ai-meter module's client option (upstream's
  # user and envKey) and the brain's alias: the minimal host loads neither
  # module, and the layer guards both with `options ?`.
  aiMeterStub = {
    options.services.ai-meter = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = false;
      };
      clients = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              user = lib.mkOption { type = lib.types.str; };
              envKey = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
              };
            };
          }
        );
        default = { };
      };
    };
    options.services.llama-chat.alias = lib.mkOption { type = lib.types.str; };
  };

  sopsModules = [
    inputs.sops-nix.nixosModules.sops
    (mod "sops.nix" "sops")
    {
      options.users.primaryUser = lib.mkOption { type = lib.types.str; };
      config = {
        users.primaryUser = "alice";
        services.sops-config.enable = true;
      };
    }
  ];

  dryRun = evalConfig [ on ];
  armedWithoutSops = evalConfig [
    on
    { services.touchbase.dryRun = false; }
  ];
  armedWithSops = evalConfig (
    sopsModules
    ++ [
      on
      { services.touchbase.dryRun = false; }
    ]
  );
  withAiMeter = evalConfig [
    on
    aiMeterStub
    {
      services.ai-meter.enable = true;
      services.llama-chat.alias = "test-brain";
    }
  ];
  armedWithAiMeter = evalConfig [
    on
    aiMeterStub
    {
      services.ai-meter.enable = true;
      services.llama-chat.alias = "test-brain";
      services.touchbase.dryRun = false;
    }
  ];
  withBackup = evalConfig [
    on
    {
      services.touchbase.backup.enable = true;
    }
  ];
  disabled = evalConfig [ ];

  unitOf =
    c:
    let
      unit = c.systemd.services.touchbase;
    in
    {
      inherit unit;
      inherit (unit) environment;
      svc = unit.serviceConfig;
      execStart = toString unit.serviceConfig.ExecStart;
      execCondition = toString unit.serviceConfig.ExecCondition;
    };

  dry = unitOf dryRun;
  armedSops = unitOf armedWithSops;
  metered = unitOf withAiMeter;
  armedMetered = unitOf armedWithAiMeter;

  gateExe =
    let
      first = lib.head (lib.splitString " " dry.execCondition);
    in
    lib.removeSuffix "'" (lib.removePrefix "'" first);

  aiEnvFile = "/run/ai-meter-keys/touchbase.env";
  secretKeys = [
    "touchbase_sender_name"
    "touchbase_sender_lines"
    "touchbase_pingen_client_id"
    "touchbase_pingen_client_secret"
    "touchbase_pingen_organisation_id"
  ];
  envKeys = [
    "TOUCHBASE_SENDER_NAME"
    "TOUCHBASE_SENDER_LINES"
    "PINGEN2_CLIENT_ID"
    "PINGEN2_CLIENT_SECRET"
    "PINGEN2_ORGANISATION_ID"
  ];
  # The template must carry one KEY= line per credential.
  hasLine = text: key: builtins.any (line: lib.hasPrefix "${key}=" line) (lib.splitString "\n" text);
  lines = text: lib.filter (line: line != "") (lib.splitString "\n" text);

  backupTimer = withBackup.systemd.timers.touchbase-backup.timerConfig;
  backupSvc = withBackup.systemd.services.touchbase-backup.serviceConfig;

  checks = {
    # 1. Dry run by default
    dry-run-default = dryRun.services.touchbase.dryRun == true;
    dry-run-flag = lib.hasInfix "--dry-run" dry.execStart;
    daemon-verb = lib.hasInfix " daemon " " ${dry.execStart} ";
    pingen-by-store-path = lib.hasInfix "/bin/pingen-spike" dry.execStart;
    gate-on-the-unit = lib.hasInfix "/bin/touchbase-arming-gate" dry.execCondition;
    dry-run-by-gate =
      dry.execCondition == lib.escapeShellArgs [
        gateExe
        "1"
        "-"
        "-"
      ];
    sender-not-in-nix =
      !(dry.environment ? TOUCHBASE_SENDER_NAME) && !(dry.environment ? TOUCHBASE_SENDER_LINES);
    db-path = dry.environment.TOUCHBASE_DB == "/var/lib/touchbase/touchbase.db";
    no-ai-route-without-the-proxy =
      !(dry.environment ? TOUCHBASE_AI_MODEL)
      && !(dry.environment ? TOUCHBASE_AI_BASE_URL)
      && dry.svc.EnvironmentFile == [ ]
      && !builtins.elem "ai-meter.service" dry.unit.wants;
    service-account = dry.svc.User == "touchbase";
    state-directory-closed = dry.svc.StateDirectoryMode == "0700";
    # Every directory the unit may write exists before its first start: one
    # that nothing creates keeps the unit skipped on a fresh host (the VM
    # test, 2026-12-25).
    staging-is-a-state-directory =
      dry.svc.StateDirectory == [
        "touchbase"
        "touchbase/staging"
      ];
    read-only-system = dry.svc.ProtectSystem == "strict";
    writes-two-directories-only =
      dry.svc.ReadWritePaths == [
        "/var/lib/touchbase"
        "/var/lib/touchbase/staging"
      ];
    restarts = dry.svc.Restart == "always";
    start-limit = dry.unit.startLimitBurst == 5 && dry.unit.startLimitIntervalSec == 300;
    failure-route = lib.length dry.unit.onFailure > 0;
    no-backup-units-by-default =
      !dryRun.systemd.services ? touchbase-backup && !dryRun.systemd.timers ? touchbase-backup;
    registry-module-absent-here = !dryRun.services ? integration;

    # 2. Armed without the sops module is refused at eval, by name
    armed-without-sops-refused = builtins.any (
      a: !a.assertion && lib.hasInfix "needs the secret file" a.message
    ) armedWithoutSops.assertions;
    armed-without-sops-no-file = armedWithoutSops.services.touchbase.environmentFile == null;

    # 3. With sops
    armed-with-sops-file =
      armedWithSops.services.touchbase.environmentFile
      == armedWithSops.sops.templates."touchbase-env".path;
    armed-with-sops-gate-arg =
      let
        path = toString armedWithSops.sops.templates."touchbase-env".path;
      in
      armedSops.execCondition == lib.escapeShellArgs [
        gateExe
        "0"
        path
        "-"
      ];
    secrets-exist = builtins.all (name: builtins.hasAttr name armedWithSops.sops.secrets) secretKeys;
    secrets-of-the-service-account = builtins.all (
      name:
      let
        s = armedWithSops.sops.secrets.${name};
      in
      s.owner == "touchbase"
      && s.group == "touchbase"
      && s.mode == "0400"
      && s.restartUnits == [ "touchbase.service" ]
    ) secretKeys;
    secrets-read-the-new-file = builtins.all (
      name:
      lib.hasSuffix "platforms/nixos/secrets/touchbase.yaml" (
        toString armedWithSops.sops.secrets.${name}.sopsFile
      )
    ) secretKeys;
    template-owned-by-the-daemon =
      armedWithSops.sops.templates."touchbase-env".owner == "touchbase"
      && armedWithSops.sops.templates."touchbase-env".mode == "0400"
      && armedWithSops.sops.templates."touchbase-env".restartUnits == [ "touchbase.service" ];
    template-has-every-key = builtins.all (hasLine
      armedWithSops.sops.templates."touchbase-env".content
    ) envKeys;
    template-has-no-other-key =
      builtins.length (lines armedWithSops.sops.templates."touchbase-env".content)
      == builtins.length envKeys;

    # 4. With ai-meter
    ai-client = withAiMeter.services.ai-meter.clients ? touchbase;
    ai-client-user = withAiMeter.services.ai-meter.clients.touchbase.user == "touchbase";
    ai-client-env-key =
      withAiMeter.services.ai-meter.clients.touchbase.envKey == "TOUCHBASE_AI_API_KEY";
    ai-route =
      metered.environment.TOUCHBASE_AI_BASE_URL
      == "http://127.0.0.1:${toString ports.ai-meter}/v1/llama-chat";
    ai-model-follows-the-brain = metered.environment.TOUCHBASE_AI_MODEL == "test-brain";
    ai-env-file-on-the-unit = lib.elem aiEnvFile (lib.toList metered.svc.EnvironmentFile);
    ai-gate-reads-the-key-file =
      metered.execCondition == lib.escapeShellArgs [
        gateExe
        "1"
        "-"
        aiEnvFile
      ];
    armed-ai-gate-arg =
      armedMetered.execCondition == lib.escapeShellArgs [
        gateExe
        "0"
        "-"
        aiEnvFile
      ];
    ai-wants-the-proxy = builtins.elem "ai-meter.service" metered.unit.wants;
    ai-after-the-mint = builtins.elem "ai-meter-keys.service" metered.unit.after;
    armed-flag-gone = !lib.hasInfix "--dry-run" armedMetered.execStart;

    # 5. Backup
    backup-unit = withBackup.systemd.services ? touchbase-backup;
    backup-as-the-owner = backupSvc.User == "touchbase";
    # The copy is the shared online-backup script (its online .backup and
    # its quick_check are the helper's own contract), writing nowhere but
    # the pool directory.
    backup-through-the-helper =
      lib.hasSuffix "-touchbase-backup" (lib.head (lib.toList backupSvc.ExecStart))
      && backupSvc.ReadWritePaths == [ "/mnt/pool/backups/touchbase" ];
    backup-slot = backupTimer.OnCalendar == "*-*-* 02:20:00";
    backup-boot-settled = backupTimer.OnBootSec == "10min";
    backup-persistent = backupTimer.Persistent == true;
    backup-timer-wanted = withBackup.systemd.timers.touchbase-backup.wantedBy == [ "timers.target" ];
    backup-after-the-daemon = builtins.elem "touchbase.service" withBackup.systemd.services.touchbase-backup.after;
    backup-dir-unit = withBackup.systemd.services ? touchbase-backup-dir;
    backup-dir-owner = lib.hasInfix "chown touchbase:touchbase /mnt/pool/backups/touchbase" withBackup.systemd.services.touchbase-backup-dir.script;
    backup-needs-the-pool =
      withBackup.systemd.services.touchbase-backup.unitConfig.RequiresMountsFor
      == [ "/mnt/pool/backups/touchbase" ];

    # 6. Disabled
    disabled-no-unit = !disabled.systemd.services ? touchbase;
    disabled-no-user = !disabled.users.users ? touchbase;

    # Nothing else of this service fails in the minimal hosts: the registry
    # module is not imported here, and base-NixOS assertions (bootloader,
    # file systems) are not this test's subject.
    no-other-touchbase-assertion-fails =
      builtins.all
        (c: builtins.filter (a: !a.assertion && lib.hasInfix "touchbase" a.message) c.assertions == [ ])
        [
          dryRun
          armedWithSops
          withAiMeter
          withBackup
          disabled
        ];
  };

  failed = lib.filterAttrs (_: v: !v) checks;
in
if failed != { } then
  pkgs.runCommand "touchbase-test" { } ''
    echo "services.touchbase FAILED checks: ${toString (builtins.attrNames failed)}"
    exit 1
  ''
else
  pkgs.runCommand "touchbase-test" { inherit gateExe; } ''
    # The builder runs under set -e: every expected refusal is taken with
    # `|| rc=$?`, never by reading $? after a failing word.
    fail() { echo "FAIL: $*" >&2; exit 1; }
    gate="$gateExe"
    work="$TMPDIR/touchbase-gate"
    mkdir -p "$work"
    run() { rc=0; "$gate" "$@" > "$work/out" 2> "$work/err" || rc=$?; }
    keys="${lib.concatStringsSep " " envKeys}"

    # 1. A dry run starts with no file at all.
    run 1 - -
    [ "$rc" -eq 0 ] || { fail "dry run was refused (rc $rc)"; cat "$work/err"; }
    grep -q "dry run" "$work/out" || fail "dry run does not say so"

    # 2. Armed with no file on the host: refused, and it says what is missing.
    run 0 - -
    [ "$rc" -eq 1 ] || fail "armed with no file must exit 1 (skipped), got $rc"
    grep -q "not starting" "$work/err" || fail "refusal does not say not starting"
    grep -q "secret file" "$work/err" || fail "refusal does not name the secret file"
    grep -q "AI key file" "$work/err" || fail "refusal does not name the AI key file"

    # 3. Armed with placeholders: refused, naming every key.
    : > "$work/secret"
    for key in $keys; do
      printf '%s=PLACEHOLDER\n' "$key" >> "$work/secret"
    done
    run 0 "$work/secret" -
    [ "$rc" -eq 1 ] || fail "a PLACEHOLDER value must exit 1, got $rc"
    grep -q "still a PLACEHOLDER" "$work/err" || fail "refusal does not say PLACEHOLDER"
    for key in $keys; do
      grep -q "'$key'" "$work/err" || fail "refusal does not name $key"
    done

    # 4. An empty value is a missing value.
    printf 'PINGEN2_CLIENT_ID=\n' > "$work/secret"
    run 0 "$work/secret" -
    [ "$rc" -eq 1 ] || fail "an empty value must exit 1, got $rc"
    grep -q "'PINGEN2_CLIENT_ID'" "$work/err" || fail "refusal does not name the empty key"

    # 5. A key the file does not carry at all is a missing value.
    printf 'TOUCHBASE_SENDER_NAME=Lars\nTOUCHBASE_SENDER_LINES=a,b\nPINGEN2_CLIENT_ID=c\nPINGEN2_CLIENT_SECRET=s\n' > "$work/secret"
    run 0 "$work/secret" -
    [ "$rc" -eq 1 ] || fail "a missing key must exit 1, got $rc"
    grep -q "'PINGEN2_ORGANISATION_ID'" "$work/err" || fail "refusal does not name the absent key"

    # 6. The secret file filled and the AI key file absent: refused for that alone.
    printf 'PINGEN2_CLIENT_ID=c\nPINGEN2_CLIENT_SECRET=s\nPINGEN2_ORGANISATION_ID=o\nTOUCHBASE_SENDER_LINES=Lars Artmann,Street 1,Town\nTOUCHBASE_SENDER_NAME=Lars Artmann\n' > "$work/secret"
    run 0 "$work/secret" -
    [ "$rc" -eq 1 ] || fail "a missing AI key file must exit 1, got $rc"
    grep -q "PLACEHOLDER" "$work/err" && fail "a filled secret file was read as a placeholder"
    grep -q "AI key file" "$work/err" || fail "refusal does not name the AI key file"

    # 7. An AI key file without the key is a missing value.
    printf 'SOMETHING_ELSE=x\n' > "$work/ai"
    run 0 "$work/secret" "$work/ai"
    [ "$rc" -eq 1 ] || fail "an AI file without the key must exit 1, got $rc"
    grep -q "'TOUCHBASE_AI_API_KEY'" "$work/err" || fail "refusal does not name the AI key"

    # 8. Both files in place: the unit starts. Double quotes are read the
    #    way systemd reads an environment file.
    printf 'TOUCHBASE_AI_API_KEY="abc123"\n' > "$work/ai"
    run 0 "$work/secret" "$work/ai"
    [ "$rc" -eq 0 ] || { fail "armed with both files must exit 0, got $rc"; cat "$work/err"; }
    grep -q "armed" "$work/out" || fail "the passing gate does not say armed"

    # 9. An unreadable file is a missing file (the build runs unprivileged,
    #    as the unit does: a file of 000 is unreadable for its own user).
    chmod 000 "$work/ai"
    if [ "$(id -u)" -ne 0 ]; then
      run 0 "$work/secret" "$work/ai"
      [ "$rc" -eq 1 ] || fail "an unreadable AI key file must exit 1, got $rc"
      grep -q "unreadable" "$work/err" || fail "refusal does not say unreadable"
    fi
    chmod 600 "$work/ai"

    touch "$out"
  ''
