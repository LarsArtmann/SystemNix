# Pins for broadwell's configuration (pure eval, no VM; 2026-12-11).
#
# systems/broadwell-modules.nix builds ONE host out of one platform module:
#
#   nixosConfigurations.broadwell   the installed laptop: the desktop and the
#                                   crush parity set
#
# There is no install image for this host (it is installed from the stock NixOS
# installer), so unlike kaby nothing here compares two hosts. What is pinned
# instead:
# the installed configuration's own shape (DNS record, DHCP on every device,
# the two labelled partitions, the desktop, key-only accounts), and the rule
# that decides when the provider keys are declared. That rule is exercised
# on fixtures in all four of its states; the real host is read only as an
# implication, so the test does not flip on the day its age recipient is
# registered.
#
# tests/test-broadwell-boot.nix boots the installed profile and proves it
# comes back after a reboot.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;

  installed = inputs.self.nixosConfigurations.broadwell.config;

  broadwellRecord = (import ../platforms/common/dns-local.nix).hostRecords.broadwell;

  armed = installed.broadwell.crush.providerKeysArmed;
  declaredKeys = builtins.attrNames installed.sops.secrets;
  providerKeys = [
    "zai_api_key"
    "gemini_api_key"
    "minimax_api_key"
  ];

  larsHome = installed.home-manager.users.lars;
  rcText = larsHome.xdg.configFile."crush/crushrc".text;
  crushJson = larsHome.xdg.configFile."crush/crush.json".text;

  # The arming rule on fixtures: the `.sops.yaml` text and the encrypted
  # file's text, through the REAL module.
  recipient = c: "age1" + lib.concatStringsSep "" (map (_: c) (lib.range 1 58));
  sopsYaml =
    anchor:
    "keys:\n  - &evo-x2 ${recipient "e"}\n"
    + lib.optionalString (anchor != null) "  - &broadwell ${anchor}\n";
  keyFile =
    recipients:
    "sops:\n    age:\n"
    + lib.concatMapStrings (
      r: "        - recipient: ${r}\n          enc: |\n            LS0tCg==\n"
    ) recipients
    + "    mac: ENC[AES256_GCM,data:x]\nzai_api_key: ENC[AES256_GCM,data:y]\n";
  armedWith =
    sopsYamlText: keyFileText:
    (lib.nixosSystem {
      inherit system;
      modules = [
        {
          _module.args.nix-ssh-config = inputs.nix-ssh-config;
          _module.args.helium = inputs.helium;
        }
        ../platforms/nixos/system/primary-user.nix
        ../platforms/nixos/system/local-network.nix
        ../platforms/nixos/broadwell/default.nix
        {
          system.stateVersion = "27.05";
          broadwell.crush.sopsYaml = pkgs.writeText "sops.yaml" sopsYamlText;
          broadwell.crush.providerKeysFile = pkgs.writeText "crush.yaml" keyFileText;
        }
      ];
    }).config.broadwell.crush.providerKeysArmed;

  cases = [
    {
      name = "installed: broadwell.lanAddress is the DNS record of broadwell.home.lan";
      pass = installed.broadwell.lanAddress == broadwellRecord;
    }
    {
      name = "installed: the desktop and crush are on, NetworkManager with them";
      pass =
        installed.broadwell.desktop.enable
        && installed.broadwell.crush.enable
        && installed.networking.networkmanager.enable;
    }
    {
      name = "installed: DHCP everywhere: no connection profile and no no-auto-default";
      pass =
        installed.networking.networkmanager.ensureProfiles.profiles == { }
        && !((installed.networking.networkmanager.settings.main or { }) ? no-auto-default);
    }
    {
      name = "installed: NetworkManager keeps the hardware MAC on the jack and the radio (the lease hangs on it)";
      pass =
        installed.networking.networkmanager.ethernet.macAddress == "permanent"
        && installed.networking.networkmanager.wifi.macAddress == "permanent";
    }
    {
      name = "installed: the root filesystem is the nixos-broadwell label";
      pass = installed.fileSystems."/".device == "/dev/disk/by-label/nixos-broadwell";
    }
    {
      name = "installed: /boot is the broadwell label";
      pass = installed.fileSystems."/boot".device == "/dev/disk/by-label/broadwell";
    }
    {
      name = "installed: the ESP's label is one mkfs.fat writes (a FAT volume label has at most 11 characters)";
      pass =
        let
          boot = installed.fileSystems."/boot";
          label = lib.last (lib.splitString "/" boot.device);
        in
        boot.fsType == "vfat"
        && lib.hasPrefix "/dev/disk/by-label/" boot.device
        && lib.stringLength label <= 11;
    }
    {
      name = "installed: nouveau is the one blacklisted kernel module (the dGPU drives nothing)";
      pass = installed.boot.blacklistedKernelModules == [ "nouveau" ];
    }
    {
      name = "installed: greetd logs lars in without a prompt into the labwc session";
      pass =
        installed.services.greetd.enable
        && installed.services.greetd.settings.default_session.user == "lars"
        && lib.hasInfix "labwc-autologin" installed.services.greetd.settings.default_session.command;
    }
    {
      name = "installed: both accounts are key-only and sshd refuses passwords";
      pass =
        installed.users.users.lars.hashedPassword == "!"
        && installed.users.users.root.hashedPassword == "!"
        && installed.services.openssh.settings.PasswordAuthentication == false;
    }
    {
      name = "installed: system.stateVersion is the nixpkgs pin's release";
      pass = installed.system.stateVersion == "27.05";
    }
    {
      name = "installed: fish for lars, bash for root";
      pass =
        installed.users.users.lars.shell.outPath == pkgs.fish.outPath
        && installed.users.users.root.shell.outPath == pkgs.bashInteractive.outPath;
    }
    {
      name = "installed: crush is on the system PATH";
      pass = builtins.any (
        package: (package.pname or null) == "crush"
      ) installed.environment.systemPackages;
    }
    {
      name = "installed: the unfree gate lets exactly crush through";
      pass =
        let
          crush = builtins.head (
            builtins.filter (package: (package.pname or null) == "crush") installed.environment.systemPackages
          );
          # allowUnfree itself is never set: a pin on a missing option would
          # throw, so the gate is read as "off unless declared".
          predicate = installed.nixpkgs.config.allowUnfreePredicate;
        in
        !(installed.nixpkgs.config.allowUnfree or false) && predicate crush && !(predicate pkgs.hello);
    }
    {
      name = "installed: the provider catalog update runs daily as lars";
      pass =
        installed.systemd.timers ? crush-update-providers
        && installed.systemd.services.crush-update-providers.serviceConfig.User == "lars";
    }
    {
      name = "installed: lars has a Home Manager home";
      pass = installed.home-manager.users ? lars;
    }
    {
      name = "installed: the generated crush.json is valid JSON";
      pass = (builtins.tryEval (builtins.fromJSON crushJson)).success;
    }
    {
      name = "installed: lars' ssh config knows broadwell and evo-x2";
      pass =
        larsHome.programs.ssh.settings.broadwell.data.HostName == broadwellRecord
        && larsHome.programs.ssh.settings ? ${broadwellRecord}
        && larsHome.programs.ssh.settings.evo-x2.data.HostName == "192.168.1.150";
    }
    {
      name = "installed: while unarmed, no secret is declared";
      pass = armed || declaredKeys == [ ];
    }
    {
      name = "installed: once armed, exactly the three provider keys are declared for lars";
      pass =
        !armed
        || (
          lib.sort builtins.lessThan declaredKeys == lib.sort builtins.lessThan providerKeys
          && builtins.all (
            name:
            let
              secret = installed.sops.secrets.${name};
            in
            secret.sopsFile == installed.broadwell.crush.providerKeysFile
            && secret.owner == "lars"
            && secret.group == "users"
            && secret.mode == "0400"
          ) providerKeys
        );
    }
    {
      name = "arming rule: no `&broadwell` anchor in .sops.yaml, not armed";
      pass = armedWith (sopsYaml null) (keyFile [ ]) == false;
    }
    {
      name = "arming rule: anchor registered, file not re-encrypted, not armed";
      pass = armedWith (sopsYaml (recipient "b")) (keyFile [ (recipient "e") ]) == false;
    }
    {
      name = "arming rule: anchor registered and file re-encrypted, armed";
      pass = armedWith (sopsYaml (recipient "b")) (keyFile [
        (recipient "e")
        (recipient "b")
      ]);
    }
    {
      name = "arming rule: a reinstalled host (new anchor, file still on the old key), not armed";
      pass =
        armedWith (sopsYaml (recipient "n")) (keyFile [
          (recipient "e")
          (recipient "b")
        ]) == false;
    }
  ];
  broken = map (case: case.name) (builtins.filter (case: !case.pass) cases);

  rcFile = pkgs.writeText "broadwell-crushrc" rcText;

  rcChecks = pkgs.runCommand "broadwell-config-test" { } ''
    fail() { echo "broadwell-config test FAILED: $1" >&2; exit 1; }
    bash -n ${rcFile} || fail "broadwell's rendered crushrc is not valid bash"
    grep -qF -- 'crush_key zai zai_api_key' ${rcFile} \
      || fail "broadwell's rendered crushrc no longer wires the zai key file"
    grep -qF -- 'if crush_at_least 0.105; then' ${rcFile} \
      || fail "broadwell's rendered crushrc lost the version gate around default-mode"
    touch $out
  '';
in
if broken == [ ] then
  rcChecks
else
  throw ''
    broadwell-config test FAILED for:
      ${lib.concatStringsSep "\n  " broken}
    broadwell's installed configuration drifted from
    systems/broadwell-modules.nix and platforms/nixos/broadwell/default.nix,
    or the arming rule changed. The names above say which pin broke; the
    design is in docs/services/broadwell.md.
  ''
