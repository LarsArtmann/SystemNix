# Pins for kaby's configuration (pure eval, no VM; 2026-12-11).
#
# systems/kaby-modules.nix builds two hosts out of one platform module, and
# they must not drift apart:
#
#   nixosConfigurations.kaby       the installed machine: the static profile
#                                  and the crush parity set
#   nixosConfigurations.kaby-iso   the install image: DHCP, no crush, no
#                                  Home Manager, no sops
#
# tests/test-kaby-network.nix boots the first and proves the address across a
# reboot. This file pins what a boot cannot show: the image's absences and
# what it carries for the install, the
# composition of the profile (DNS record, interface and resolvers come from
# their single sources), and the rule that decides when the provider keys are
# declared. That rule is exercised on fixtures in all four of its states;
# the real host is read only as an implication, so the test does not flip on
# the day its age recipient is registered.
{
  pkgs,
  inputs,
  system,
}:
let
  lib = inputs.nixpkgs.lib;

  installed = inputs.self.nixosConfigurations.kaby.config;
  image = inputs.self.nixosConfigurations.kaby-iso.config;

  kabyRecord = (import ../platforms/common/dns-local.nix).hostRecords.kaby;

  lan = installed.networking.local;
  lanPrefix = lib.last (lib.splitString "/" lan.subnet);
  lanProfile = installed.networking.networkmanager.ensureProfiles.profiles.kaby-lan or null;

  armed = installed.kaby.crush.providerKeysArmed;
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
    + lib.optionalString (anchor != null) "  - &kaby ${anchor}\n";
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
        { _module.args.nix-ssh-config = inputs.nix-ssh-config; }
        ../platforms/nixos/system/primary-user.nix
        ../platforms/nixos/system/local-network.nix
        ../platforms/nixos/kaby/default.nix
        {
          system.stateVersion = "26.11";
          kaby.crush.sopsYaml = pkgs.writeText "sops.yaml" sopsYamlText;
          kaby.crush.providerKeysFile = pkgs.writeText "crush.yaml" keyFileText;
        }
      ];
    }).config.kaby.crush.providerKeysArmed;

  # kaby.ai on the REAL module with a fixture model: the unit's shape and
  # the projector rule (lib/llama-mmproj.nix) without the box.
  # A string on purpose: interpolating a path copies the FILE into the store as
  # its own path on this nix (2.35.6), so `${fixtureModel}` and the unit's
  # `toString` of it named two paths until 2026-12-22.
  fixtureModel = toString ./fixtures/llama-mmproj/qwen-like/model-00001-of-00002.gguf;
  aiWith =
    extra:
    (lib.nixosSystem {
      inherit system;
      modules = [
        { _module.args.nix-ssh-config = inputs.nix-ssh-config; }
        ../platforms/nixos/system/primary-user.nix
        ../platforms/nixos/system/local-network.nix
        ../platforms/nixos/kaby/default.nix
        {
          # No stateVersion here: the platform module sets it (25.11), and a
          # second value conflicts when a case walks the whole assertion list.
          kaby.ai.enable = true;
          kaby.ai.model = fixtureModel;
        }
        extra
      ];
    }).config;
  ai = aiWith { };
  aiExec = c: c.systemd.services.llama-kaby.serviceConfig.ExecStart;
  # lib.hasInfix goes through builtins.match, which takes no string with a
  # store context; these lines name a fixture file.
  hasInfix =
    needle: line:
    lib.hasInfix (builtins.unsafeDiscardStringContext needle) (
      builtins.unsafeDiscardStringContext line
    );

  cases = [
    {
      name = "installed: kaby.lanAddress is the DNS record of kaby.home.lan";
      pass = installed.kaby.lanAddress == kabyRecord;
    }
    {
      name = "installed: the static profile and crush are on, NetworkManager with them";
      pass =
        installed.kaby.staticAddress.enable
        && installed.kaby.crush.enable
        && installed.networking.networkmanager.enable;
    }
    {
      name = "installed: NetworkManager makes no default profile for a wired device";
      pass = installed.networking.networkmanager.settings.main.no-auto-default == "*";
    }
    {
      name = "installed: exactly one connection profile, kaby-lan";
      pass =
        builtins.attrNames installed.networking.networkmanager.ensureProfiles.profiles == [ "kaby-lan" ]
        && lanProfile != null;
    }
    {
      name = "installed: kaby-lan is a manual ethernet profile that is not pinned to an interface name";
      pass =
        lanProfile != null
        &&
          lanProfile.connection == {
            id = "kaby-lan";
            type = "ethernet";
            autoconnect = true;
          };
    }
    {
      name = "installed: kaby-lan carries the DNS record with the LAN prefix and gateway";
      pass =
        lanProfile != null
        && lanProfile.ipv4.method == "manual"
        && lanProfile.ipv4.address1 == "${kabyRecord}/${lanPrefix},${lan.gateway}"
        && lanProfile.ipv4.gateway == lan.gateway;
    }
    {
      name = "installed: kaby-lan resolves through both dnsblockd nodes, the virtual address first";
      pass = lanProfile != null && lanProfile.ipv4.dns == "${lan.virtualIP};${lan.piIP};";
    }
    {
      name = "installed: networking.local.lanIP means this machine";
      pass = lan.lanIP == kabyRecord;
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
      name = "installed: lars' ssh config knows kaby and evo-x2";
      pass =
        larsHome.programs.ssh.settings.kaby.data.HostName == kabyRecord
        && larsHome.programs.ssh.settings ? ${kabyRecord}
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
            secret.sopsFile == installed.kaby.crush.providerKeysFile
            && secret.owner == "lars"
            && secret.group == "users"
            && secret.mode == "0400"
          ) providerKeys
        );
    }
    {
      name = "arming rule: no `&kaby` anchor in .sops.yaml, not armed";
      pass = armedWith (sopsYaml null) (keyFile [ ]) == false;
    }
    {
      name = "arming rule: anchor registered, file not re-encrypted, not armed";
      pass = armedWith (sopsYaml (recipient "k")) (keyFile [ (recipient "e") ]) == false;
    }
    {
      name = "arming rule: anchor registered and file re-encrypted, armed";
      pass = armedWith (sopsYaml (recipient "k")) (keyFile [
        (recipient "e")
        (recipient "k")
      ]);
    }
    {
      name = "arming rule: a reinstalled host (new anchor, file still on the old key), not armed";
      pass =
        armedWith (sopsYaml (recipient "n")) (keyFile [
          (recipient "e")
          (recipient "k")
        ]) == false;
    }
    {
      name = "ai: the server starts through llama-mmproj-exec and requires the model's projector by default (owner directive 2026-12-21)";
      pass =
        ai.kaby.ai.mmproj == true
        && hasInfix "/llama-mmproj-exec require ${fixtureModel} - -- /nix/store/" (aiExec ai)
        && hasInfix " --model ${fixtureModel} " (aiExec ai);
    }
    {
      name = "ai: mmproj = false renders off";
      pass = hasInfix "/llama-mmproj-exec off ${fixtureModel} - -- " (
        aiExec (aiWith {
          kaby.ai.mmproj = false;
        })
      );
    }
    {
      name = "ai: a projector named as a path is the wrapper's argument";
      pass =
        hasInfix "/llama-mmproj-exec auto ${fixtureModel} ${dirOf fixtureModel}/mmproj-Model-F16.gguf -- "
          (
            aiExec (aiWith {
              kaby.ai.mmproj = "${dirOf fixtureModel}/mmproj-Model-F16.gguf";
            })
          );
    }
    {
      name = "ai: a projector that is not there is not caught by an assertion";
      pass =
        builtins.any (a: !a.assertion && hasInfix "does not exist" a.message)
          (aiWith { kaby.ai.mmproj = "${dirOf fixtureModel}/nope.gguf"; }).assertions;
    }
    {
      name = "image: DHCP, no static profile, no crush";
      pass = !image.kaby.staticAddress.enable && !image.kaby.crush.enable;
    }
    {
      name = "image: no connection profile and no no-auto-default";
      pass =
        image.networking.networkmanager.ensureProfiles.profiles == { }
        && !((image.networking.networkmanager.settings.main or { }) ? no-auto-default);
    }
    {
      name = "image: no sops, no Home Manager, no crush, no catalog timer";
      pass =
        !(image ? sops)
        && !(image ? home-manager)
        && !builtins.any (package: (package.pname or null) == "crush") image.environment.systemPackages
        && !(image.systemd.timers ? crush-update-providers);
    }
    {
      # 2026-12-11: the install has to work on a box with no key and no
      # network, so the medium carries the installed system itself and names
      # it in one file (evaluating the flake there reads owner repos over SSH).
      name = "image: the installed system is on the medium and named in /etc/kaby-system";
      pass =
        builtins.elem installed.system.build.toplevel image.isoImage.storeContents
        && builtins.any (entry: entry.target == "/etc/kaby-system") image.isoImage.contents;
    }
  ];
  broken = map (case: case.name) (builtins.filter (case: !case.pass) cases);

  rcFile = pkgs.writeText "kaby-crushrc" rcText;
  rcChecks = pkgs.runCommand "kaby-config-test" { } ''
    fail() { echo "kaby-config test FAILED: $1" >&2; exit 1; }
    bash -n ${rcFile} || fail "kaby's rendered crushrc is not valid bash"
    grep -qF -- 'crush_key zai zai_api_key' ${rcFile} \
      || fail "kaby's rendered crushrc no longer wires the zai key file"
    grep -qF -- 'if crush_at_least 0.105; then' ${rcFile} \
      || fail "kaby's rendered crushrc lost the version gate around default-mode"
    touch $out
  '';
in
if broken == [ ] then
  rcChecks
else
  throw ''
    kaby-config test FAILED for:
      ${lib.concatStringsSep "\n  " broken}
    kaby's two hosts drifted from systems/kaby-modules.nix and
    platforms/nixos/kaby/default.nix, or the arming rule changed. The names
    above say which pin broke; the design is in docs/services/kaby.md.
  ''
