# Pure-eval test for the optional Storbi + Grimmory integration on the
# SystemNix side (modules/nixos/services/storbi.nix,
# modules/nixos/services/grimmory.nix, modules/nixos/services/sops.nix).
# No VM boot: assertions over the resolved config of minimal hosts built
# with lib.nixosSystem, plus one build-time read of the realised provision
# script (its shellcheck runs when the derivation is built).
#
#   1. Both services enabled: storbi gets the loopback Grimmory URL, the
#      dedicated `storbi` account name, EUR and the sops-rendered env file;
#      the password secret/template exist and restart both units; the
#      provisioner receives the password as a credential and its script
#      creates/converges the dedicated account.
#   2. storbi enabled without Grimmory: no integration env, no environment
#      file, no secret and no template (the feature stays off).
#   3. Grimmory enabled without storbi: no Storbi secret/template and the
#      provisioner gets no storbi-password credential (its script's
#      manage_storbi switch stays 0).
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;
  shared = import ./shared.nix lib;
  mod = shared.mod inputs;
  inherit (import ../lib/default.nix lib) ports;

  baseModules = [
    inputs.sops-nix.nixosModules.sops
    (mod "sops.nix" "sops")
    (mod "catalog.nix" "catalog")
    (mod "storbi.nix" "storbi")
    (mod "grimmory.nix" "grimmory")
    {
      options.users.primaryUser = lib.mkOption { type = lib.types.str; };
      options.services.integration = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        default = { };
      };
    }
    {
      networking.domain = "home.lan";
      users.primaryUser = "alice";
      services.sops-config.enable = true;
    }
  ];

  evalConfig =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = baseModules ++ [ { system.stateVersion = "26.11"; } ] ++ extra;
    }).config;

  both = evalConfig [
    {
      services.storbi.enable = true;
      services.grimmory.enable = true;
    }
  ];
  storbiOnly = evalConfig [
    {
      services.storbi.enable = true;
    }
  ];
  grimmoryOnly = evalConfig [
    {
      services.grimmory.enable = true;
    }
  ];

  pretty = lib.generators.toPretty { };
  template = both.sops.templates."storbi-env";
  secret = both.sops.secrets.storbi_grimmory_password;
  provision = both.systemd.services.grimmory-provision;
  provisionOnly = grimmoryOnly.systemd.services.grimmory-provision;
  provisionScript = provision.serviceConfig.ExecStart;
  provisionScriptOnly = provisionOnly.serviceConfig.ExecStart;

  asList = value: if builtins.isList value then value else [ value ];
  templateLines = lib.filter (line: line != "") (lib.splitString "\n" template.content);
  envFileOnUnit = asList both.systemd.services.storbi.serviceConfig.EnvironmentFile;
  envFileOnStorbiOnly = storbiOnly.systemd.services.storbi.serviceConfig.EnvironmentFile or null;
  storbiUnitEnv = both.systemd.services.storbi.serviceConfig.Environment;
  storbiOnlyEnv = storbiOnly.systemd.services.storbi.serviceConfig.Environment;

  credential = name: list: lib.any (c: lib.hasPrefix "${name}:" c) list;
  provisionCredentials = asList provision.serviceConfig.LoadCredential;
  provisionOnlyCredentials = asList provisionOnly.serviceConfig.LoadCredential;
  secretPath = toString secret.path;
  adminSecretPath = toString both.sops.secrets.grimmory_admin_password.path;

  checks = {
    # 1. Both services enabled
    storbi-url-is-loopback-grimmory =
      both.services.storbi.environment.STORBI_GRIMMORY_URL
      == "http://127.0.0.1:${toString ports.grimmory}";
    storbi-username-is-dedicated =
      both.services.storbi.environment.STORBI_GRIMMORY_USERNAME == "storbi";
    storbi-currency-is-eur = both.services.storbi.environment.STORBI_GRIMMORY_CURRENCY == "EUR";
    storbi-password-not-in-environment = !(both.services.storbi.environment ? STORBI_GRIMMORY_PASSWORD);
    storbi-env-file-is-template =
      both.services.storbi.environmentFile == template.path && envFileOnUnit == [ template.path ];
    storbi-env-on-unit =
      lib.elem "STORBI_GRIMMORY_URL=http://127.0.0.1:${toString ports.grimmory}" storbiUnitEnv
      && lib.elem "STORBI_GRIMMORY_USERNAME=storbi" storbiUnitEnv
      && lib.elem "STORBI_GRIMMORY_CURRENCY=EUR" storbiUnitEnv
      && !(lib.any (lib.hasPrefix "STORBI_GRIMMORY_PASSWORD") storbiUnitEnv);
    secret-declared-for-both =
      builtins.hasAttr "storbi_grimmory_password" both.sops.secrets
      && lib.hasSuffix "platforms/nixos/secrets/storbi.yaml" (toString secret.sopsFile)
      && secret.owner == "root"
      && secret.group == "root"
      && secret.mode == "0400"
      &&
        secret.restartUnits == [
          "grimmory-provision.service"
          "storbi.service"
        ];
    template-declared-root-only =
      builtins.hasAttr "storbi-env" both.sops.templates
      && template.owner == "root"
      && template.group == "root"
      && template.mode == "0400"
      && template.restartUnits == [ "storbi.service" ];
    template-carries-exactly-the-password =
      builtins.length templateLines == 1
      && lib.hasPrefix "STORBI_GRIMMORY_PASSWORD=" (lib.head templateLines)
      && !(lib.hasInfix "STORBI_GRIMMORY_URL=" template.content)
      && !(lib.hasInfix "STORBI_GRIMMORY_USERNAME=" template.content);
    provisioner-gets-both-credentials =
      credential "admin-password" provisionCredentials
      && credential "storbi-password" provisionCredentials
      && lib.elem "admin-password:${adminSecretPath}" provisionCredentials
      && lib.elem "storbi-password:${secretPath}" provisionCredentials;

    # 2. storbi alone: integration off, no secret or template
    storbi-only-no-integration-env =
      storbiOnly.services.storbi.environmentFile == null
      && envFileOnStorbiOnly == null
      && !(storbiOnly.services.storbi.environment ? STORBI_GRIMMORY_URL)
      && !(storbiOnly.services.storbi.environment ? STORBI_GRIMMORY_USERNAME)
      && !(lib.any (lib.hasPrefix "STORBI_GRIMMORY_") storbiOnlyEnv);
    storbi-only-no-sops-surface =
      !(builtins.hasAttr "storbi_grimmory_password" storbiOnly.sops.secrets)
      && !(builtins.hasAttr "storbi-env" storbiOnly.sops.templates);

    # 3. Grimmory alone: no Storbi secret/template/credential
    grimmory-only-no-storbi-sops =
      !(builtins.hasAttr "storbi_grimmory_password" grimmoryOnly.sops.secrets)
      && !(builtins.hasAttr "storbi-env" grimmoryOnly.sops.templates);
    grimmory-only-gets-admin-credential-only =
      provisionOnlyCredentials
      == [ "admin-password:${toString grimmoryOnly.sops.secrets.grimmory_admin_password.path}" ];
  };

  failed = lib.filterAttrs (_: value: !value) checks;
in
if failed != { } then
  pkgs.runCommand "storbi-eval-test" { } ''
    echo "services.storbi FAILED checks: ${toString (builtins.attrNames failed)}"
    exit 1
  ''
else
  pkgs.runCommand "storbi-eval-test"
    {
      inherit provisionScript provisionScriptOnly;
    }
    ''
      fail() { echo "FAIL: $*" >&2; exit 1; }

      # The realised provisioner script: the Storbi account block must create
      # the dedicated admin (the force-only local login rule), converge its
      # libraries/permissions, and reset the password from sops when login
      # fails. The script must still be built + shellchecked by this test.
      grep -q 'storbi_user=storbi' "$provisionScript" || fail "provision script does not name the storbi account"
      grep -q 'manage_storbi=1' "$provisionScript" || fail "both-enabled script does not enable the storbi account block"
      grep -q 'CREDENTIALS_DIRECTORY}/storbi-password' "$provisionScript" || fail "provision script does not read the storbi password credential"
      grep -q '/api/v1/auth/register' "$provisionScript" || fail "provision script does not create the storbi account"
      grep -q 'permissionAdmin:true' "$provisionScript" || fail "provision script does not mark the storbi account admin for force-only login"
      grep -q 'permissions:{admin:true}' "$provisionScript" || fail "provision script does not converge the storbi permissions"
      grep -q 'did not keep the admin permission' "$provisionScript" || fail "provision script does not verify the admin permission"
      grep -q 'assignedLibraries:' "$provisionScript" || fail "provision script does not assign the storbi libraries"
      grep -q '/api/v1/users/change-user-password' "$provisionScript" || fail "provision script does not converge the storbi password"
      grep -q 'still cannot log in after the password reset' "$provisionScript" || fail "provision script does not verify the storbi password after reset"
      grep -q 'storbi_password=' "$provisionScript" || fail "provision script carries no storbi password flow"

      grep -q 'manage_storbi=0' "$provisionScriptOnly" || fail "grimmory-only script must switch the storbi block off"

      touch "$out"
    ''
