# Pins for broadwell's configuration (pure eval, no VM; 2026-12-11).
#
# systems/broadwell-modules.nix builds ONE host out of one platform module:
#
#   nixosConfigurations.broadwell   the installed laptop: the desktop and the
#                                   crush parity set
#
# There is no install image for this host (it is installed from the stock NixOS
# installer), so unlike kaby nothing here compares two hosts. What is pinned
# instead: the installed configuration's own shape (DNS record, the static
# wired profile, the two labelled partitions, the desktop, key-only accounts),
# the AI route (the box holds no provider key: the ai-meter client key, the
# LAN door's URL and the CA that signs it), and the rule that decides when
# the client key is declared. That rule is exercised on fixtures in all four
# of its states; the real host is read only as an implication, so the test
# does not flip on the day its age recipient is registered.
#
# tests/test-broadwell-boot.nix boots the installed profile and proves it
# comes back after a reboot, on the same address.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;

  installed = inputs.self.nixosConfigurations.broadwell.config;

  dnsLocal = import ../platforms/common/dns-local.nix;
  broadwellRecord = dnsLocal.hostRecords.broadwell;
  aiMeterApi = import ../platforms/common/ai-meter-api.nix;

  lan = installed.networking.local;
  lanPrefix = lib.last (lib.splitString "/" lan.subnet);
  lanProfile = installed.networking.networkmanager.ensureProfiles.profiles.broadwell-lan or null;

  armed = installed.broadwell.crush.clientKeyArmed;
  declaredKeys = builtins.attrNames installed.sops.secrets;
  clientKey = "ai-meter-client-key";

  larsHome = installed.home-manager.users.lars;
  rcText = larsHome.xdg.configFile."crush/crushrc".text;
  crushJson = larsHome.xdg.configFile."crush/crush.json".text;

  # The lid backlight handler as the machine runs it.
  lidBacklight = installed.systemd.services.broadwell-lid-backlight.serviceConfig.ExecStart;

  # The CA the box trusts for the LAN door, as the platform module read it
  # out of the dnsblockd nodes' own trust anchor.
  trustedCertificates = installed.security.pki.certificates;
  dnsblockdCaPem = lib.head trustedCertificates;

  # The lines of the rc that route a provider through the door, and the
  # health gate in front of them, as the test looks for them.
  meteredLine =
    upstream:
    ''provider add ${upstream} --base-url "${installed.broadwell.crush.aiMeterUrl}${aiMeterApi.upstreamPath upstream}" --api-key "$(cat ${installed.broadwell.crush.clientKeyPath})" --disable false'';
  meteredZai = meteredLine "zai";
  meteredGemini = meteredLine "gemini";
  healthGate = ''[ "$(curl -fsS --max-time 3 "${installed.broadwell.crush.aiMeterHealthUrl}" 2>/dev/null)" = '{"status":"ok"}' ]; then'';
  rendererZaiLine = "crush_key zai zai_api_key";

  # The arming rule on fixtures: the `.sops.yaml` text and the encrypted
  # file's text, through the REAL module, which answers with the flag the
  # secret is declared under and with the recipient the deploy script
  # compares the machine's host key with.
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
    + "    mac: ENC[AES256_GCM,data:x]\nclient_key: ENC[AES256_GCM,data:y]\n";
  ruleWith =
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
          broadwell.crush.clientKeyFile = pkgs.writeText "ai-meter-broadwell.yaml" keyFileText;
        }
      ];
    }).config.broadwell.crush;
  armedWith = sopsYamlText: keyFileText: (ruleWith sopsYamlText keyFileText).clientKeyArmed;
  recipientWith = sopsYamlText: keyFileText: (ruleWith sopsYamlText keyFileText).ageRecipient;

  cases = [
    {
      name = "installed: broadwell.lanAddress is the DNS record of broadwell.home.lan";
      pass = installed.broadwell.lanAddress == broadwellRecord;
    }
    {
      name = "installed: the static profile, the desktop and crush are on, NetworkManager with them";
      pass =
        installed.broadwell.staticAddress.enable
        && installed.broadwell.desktop.enable
        && installed.broadwell.crush.enable
        && installed.networking.networkmanager.enable;
    }
    {
      name = "installed: NetworkManager makes no default profile for a wired device";
      pass = installed.networking.networkmanager.settings.main.no-auto-default == "*";
    }
    {
      name = "installed: exactly one connection profile, broadwell-lan";
      pass =
        builtins.attrNames installed.networking.networkmanager.ensureProfiles.profiles == [
          "broadwell-lan"
        ]
        && lanProfile != null;
    }
    {
      name = "installed: broadwell-lan is a manual ethernet profile that is not pinned to an interface name";
      pass =
        lanProfile != null
        &&
          lanProfile.connection == {
            id = "broadwell-lan";
            type = "ethernet";
            autoconnect = true;
          };
    }
    {
      name = "installed: broadwell-lan carries the DNS record with the LAN prefix and gateway";
      pass =
        lanProfile != null
        && lanProfile.ipv4.method == "manual"
        && lanProfile.ipv4.address1 == "${broadwellRecord}/${lanPrefix},${lan.gateway}"
        && lanProfile.ipv4.gateway == lan.gateway;
    }
    {
      name = "installed: broadwell-lan resolves through both dnsblockd nodes, the virtual address first";
      pass = lanProfile != null && lanProfile.ipv4.dns == "${lan.virtualIP};${lan.piIP};";
    }
    {
      name = "installed: networking.local.lanIP means this machine";
      pass = lan.lanIP == broadwellRecord;
    }
    {
      # Whichever profile is first at boot decides the address (kaby,
      # 2026-12-10); the explicit activation is what makes it the declared one.
      name = "installed: writing the profile is followed by switching it up";
      pass = lib.any (line: lib.hasSuffix "nmcli connection up broadwell-lan" line) (
        lib.toList installed.systemd.services.NetworkManager-ensure-profiles.serviceConfig.ExecStartPost
      );
    }
    {
      name = "installed: NetworkManager keeps the hardware MAC on the jack and the radio (the static address and the published name hang on it)";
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
      name = "installed: a closed lid changes nothing for logind, on AC and on battery (used like a server)";
      pass =
        installed.services.logind.settings.Login.HandleLidSwitch == "ignore"
        && installed.services.logind.settings.Login.HandleLidSwitchExternalPower == "ignore";
    }
    {
      name = "installed: acpid runs the lid backlight handler for every lid event, and once at boot after the saved brightness is restored";
      pass =
        installed.services.acpid.enable
        && installed.services.acpid.handlers.lid-backlight.event == "button/lid.*"
        && installed.systemd.services ? broadwell-lid-backlight
        && lib.elem "systemd-backlight@backlight:intel_backlight.service" installed.systemd.services.broadwell-lid-backlight.after;
    }
    {
      name = "installed: greetd logs lars in without a prompt into the labwc session";
      pass =
        installed.services.greetd.enable
        && installed.services.greetd.settings.default_session.user == "lars"
        && lib.hasInfix "labwc-autologin" installed.services.greetd.settings.default_session.command;
    }
    {
      # platforms/nixos/broadwell/keyboard.nix: the Latitude's keyboard is German.
      name = "installed: the console map is the German one (the Latitude's keyboard is QWERTZ)";
      pass = installed.broadwell.keyboardLayout == "de" && installed.console.keyMap == "de-latin1";
    }
    {
      name = "installed: labwc starts on the German layout and a 105-key model";
      pass =
        larsHome.xdg.configFile ? "labwc/environment"
        && larsHome.xdg.configFile."labwc/environment".text == "XKB_DEFAULT_LAYOUT=de\nXKB_DEFAULT_MODEL=pc105\n";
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
      # The door's name is a contract file both hosts import (evo-x2's
      # registry asserts the name against the same list).
      name = "installed: the AI route is evo-x2's ai-meter over the LAN door, a name the fleet's DNS list carries";
      pass =
        installed.broadwell.crush.aiMeterUrl
        == "https://${aiMeterApi.subdomain}.${installed.networking.domain}"
        &&
          installed.broadwell.crush.aiMeterHealthUrl
          == "https://${aiMeterApi.subdomain}.${installed.networking.domain}${aiMeterApi.healthPath}"
        && builtins.elem aiMeterApi.subdomain dnsLocal.localSubdomains
        && installed.broadwell.crush.clientKeyPath == "/run/secrets/${clientKey}";
    }
    {
      name = "installed: exactly one certificate is trusted on top of the public bundle: the dnsblockd CA, one PEM block";
      pass =
        trustedCertificates == [ dnsblockdCaPem ]
        && lib.hasPrefix "-----BEGIN CERTIFICATE-----\n" dnsblockdCaPem
        && lib.hasSuffix "\n-----END CERTIFICATE-----" dnsblockdCaPem
        && builtins.length (lib.splitString "-----BEGIN CERTIFICATE-----" dnsblockdCaPem) == 2
        && !lib.hasInfix "\n " dnsblockdCaPem;
    }
    {
      name = "installed: while unarmed, no secret is declared";
      pass = armed || declaredKeys == [ ];
    }
    {
      name = "installed: once armed, exactly the ai-meter client key is declared for lars, and no provider key";
      pass =
        !armed
        || (
          lib.sort builtins.lessThan declaredKeys == [ clientKey ]
          && installed.sops.secrets.${clientKey}.sopsFile == installed.broadwell.crush.clientKeyFile
          && installed.sops.secrets.${clientKey}.key == "client_key"
          && installed.sops.secrets.${clientKey}.owner == "lars"
          && installed.sops.secrets.${clientKey}.group == "users"
          && installed.sops.secrets.${clientKey}.mode == "0400"
        );
    }
    {
      name = "arming rule: no `&broadwell` anchor in .sops.yaml, not armed";
      pass = armedWith (sopsYaml null) (keyFile [ ]) == false;
    }
    {
      name = "arming rule: anchor registered, file not encrypted for it, not armed";
      pass = armedWith (sopsYaml (recipient "b")) (keyFile [ (recipient "e") ]) == false;
    }
    {
      name = "arming rule: anchor registered and file encrypted for it, armed";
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
    {
      name = "arming rule: the recipient the deploy script compares the machine's host key with is the anchor, and empty without one";
      pass =
        recipientWith (sopsYaml null) (keyFile [ ]) == ""
        && recipientWith (sopsYaml (recipient "b")) (keyFile [ (recipient "e") ]) == recipient "b";
    }
  ];
  broken = map (case: case.name) (builtins.filter (case: !case.pass) cases);

  rcFile = pkgs.writeText "broadwell-crushrc" rcText;
  caFile = pkgs.writeText "broadwell-dnsblockd-ca.pem" dnsblockdCaPem;
  # sha256 of the CA's DER form. The certificate is the one in
  # platforms/nixos/system/dns-blocker-config.nix; a rotated CA updates it.
  dnsblockdCaDerSha256 = "eea9e1be592b9d7b194a08714a2bfbeca67f961d307b214cd2ce82c6b60d4988";

  rcChecks = pkgs.runCommand "broadwell-config-test" { nativeBuildInputs = [ pkgs.openssl ]; } ''
    fail() { echo "broadwell-config test FAILED: $1" >&2; exit 1; }
    bash -n ${rcFile} || fail "broadwell's rendered crushrc is not valid bash"
    grep -qF -- '${rendererZaiLine}' ${rcFile} \
      || fail "broadwell's rendered crushrc lost the renderer's zai key line, which the metered provider add overrides"
    grep -qF -- 'if crush_at_least 0.105; then' ${rcFile} \
      || fail "broadwell's rendered crushrc lost the version gate around default-mode"
    grep -qF -f ${pkgs.writeText "metered-zai" meteredZai} ${rcFile} \
      || fail "broadwell's rendered crushrc no longer routes zai through the ai-meter LAN door"
    grep -qF -f ${pkgs.writeText "metered-gemini" meteredGemini} ${rcFile} \
      || fail "broadwell's rendered crushrc no longer routes gemini through the ai-meter LAN door"
    grep -qF -f ${pkgs.writeText "health-gate" healthGate} ${rcFile} \
      || fail "broadwell's rendered crushrc lost the body-checked health gate in front of the metered providers"
    # Later statements win: the metered line must follow the renderer's.
    key_line=$(grep -nF -- '${rendererZaiLine}' ${rcFile} | cut -d: -f1)
    metered_line=$(grep -nF -f ${pkgs.writeText "metered-zai" meteredZai} ${rcFile} | cut -d: -f1)
    test -n "$key_line" && test -n "$metered_line" && test "$key_line" -lt "$metered_line" \
      || fail "the metered zai line does not follow the renderer's crush_key line"
    openssl x509 -in ${caFile} -noout -checkend 86400 2>/dev/null \
      || fail "the dnsblockd CA broadwell trusts expires within a day (rotate it in platforms/nixos/system/dns-blocker-config.nix)"
    test "$(openssl x509 -in ${caFile} -outform DER | sha256sum | cut -d' ' -f1)" = "${dnsblockdCaDerSha256}" \
      || fail "the certificate in security.pki.certificates is not the dnsblockd CA of platforms/nixos/system/dns-blocker-config.nix"
    test "$(openssl x509 -in ${caFile} -noout -ext basicConstraints | tail -n 1 | tr -d ' ')" = "CA:TRUE" \
      || fail "the certificate in security.pki.certificates is not a CA"

    # The lid backlight handler (platforms/nixos/broadwell/lid.nix) against
    # fake trees: closed, open, a second event while closed, and the VM.
    lid_fake=$(mktemp -d)
    lid_mk() {
      mkdir -p "$lid_fake/$1/backlight/intel_backlight" "$lid_fake/$1/lid/LID0" "$lid_fake/$1/run"
      echo 937 > "$lid_fake/$1/backlight/intel_backlight/max_brightness"
      echo "$3" > "$lid_fake/$1/backlight/intel_backlight/brightness"
      [ -z "$2" ] || echo "state: $2" > "$lid_fake/$1/lid/LID0/state"
    }
    lid_run() {
      LID_BACKLIGHT_ROOT="$lid_fake/$1/backlight" LID_LID_STATE_DIR="$lid_fake/$1/lid" LID_BACKLIGHT_SAVED_DIR="$lid_fake/$1/run" \
        "${lidBacklight}" > "$lid_fake/out" 2>&1 \
        || fail "the lid backlight handler exits non-zero ($1): $(cat "$lid_fake/out")"
    }
    lid_value() { cat "$lid_fake/$1/backlight/intel_backlight/brightness"; }
    lid_saved() { cat "$lid_fake/$1/run/intel_backlight" 2>/dev/null || echo none; }
    lid_mk a closed 600
    lid_run a
    test "$(lid_value a)" = 0 || fail "lid closed: the backlight is not off"
    test "$(lid_saved a)" = 600 || fail "lid closed: the brightness to restore was not kept"
    echo 1 > "$lid_fake/a/backlight/intel_backlight/brightness"
    lid_run a
    test "$(lid_saved a)" = 600 || fail "a second lid event while closed made 0 the value to restore"
    echo "state: open" > "$lid_fake/a/lid/LID0/state"
    lid_run a
    test "$(lid_value a)" = 600 || fail "lid open: the backlight is not back at its saved value"
    test "$(lid_saved a)" = none || fail "lid open: the saved brightness outlived the reopening"
    # No lid state readable (a machine without a lid): nothing is touched.
    lid_mk b "" 600
    lid_run b
    test "$(lid_value b)" = 600 || fail "without a readable lid state the handler touched the backlight"
    grep -q "no readable lid state" "$lid_fake/out" || fail "without a readable lid state the handler said nothing"
    # No backlight (the VM): exit 0.
    lid_mk c closed 600
    mv "$lid_fake/c/backlight" "$lid_fake/c/backlight-away"
    lid_run c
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
