# Runbook: docs/services/lg-tv.md
#
# The television's boot hook, kept true from this host.
#
# The rooted television runs no Nix: the hook, the certificate and the key
# file it needs live in this tree, and the script of pkgs/television
# (television-apply) puts them there and reads every fact back. Between two
# runs of that script by hand nothing looked at the set: its hook failed at
# every boot for three days (the build had rewritten its shebang into a store
# path) and the root shell of the set answered the whole LAN, until an SSH
# read found it on 2026-12-21.
#
# This module makes the comparison on a timer. A television that carries what
# the running generation carries passes. One that differs gets the files of
# the generation applied from here and is compared again. One that does not
# answer (switched off, or its network down) is left alone and holds nothing
# up: nothing can reach a shell of a set that is off, and the next look finds
# it. So the set follows the deployed generation without a person, and a hook
# that fails at a boot is re-applied at the next look, ten minutes at most.
#
# The unit needs nothing of this host but the key: it is an SSH client. It runs
# under a user that exists for the length of the run (DynamicUser) and gets the
# two halves of the key as credentials, which PID 1 reads from /home before the
# unit starts. Its first shape ran as root without capabilities and read the
# key under /home itself: that is no reader (root without CAP_DAC_OVERRIDE
# cannot open a 0600 file of another user), and the watch failed on each of
# its 127 runs under two generations, from 2026-12-21 10:49 to 2026-12-22
# 17:58, while every line of its evaluation read well.
# tests/test-television-hook-vm.nix starts the real unit for that reason.
#
#   services.television-hook.enable   on evo-x2
#   the facts compared                read_state in pkgs/television/apply.sh
#   the proof of the boot             /tmp/systemnix-hook-ran on the set (hook.log beside the certificate: one line per run)
{ inputs, ... }: {
  flake.nixosModules.television-hook =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        harden
        ioTier
        onFailure
        serviceOneshotDefaults
        ;

      cfg = config.services.television-hook;
      dnsLocal = import ../../../platforms/common/dns-local.nix;

      # The script and the files of the running generation, the hwid CLI and btop of the set among them: the same
      # arguments as the flake app and the package of the same name, so the store path is one.
      apply = pkgs.callPackage ../../../pkgs/television.nix {
        src = ../../../pkgs/television;
        television = dnsLocal.hostRecords.television;
        localNetworkModule = ../../../platforms/nixos/system/local-network.nix;
        hwidArmv7lStatic =
          inputs.hardware-identity.packages.${pkgs.stdenv.hostPlatform.system}.hwid-armv7l-static or null;
        btopArmv7lStatic =
          inputs.self.packages.${pkgs.stdenv.hostPlatform.system}.btop-armv7l-static or null;
      };

      unit = "television-hook";

      # Compare, then apply on a difference. The script's own words are the
      # contract: "no SSH answer from" is its line for a set that is off. A test
      # puts a fake in place of the script through TELEVISION_APPLY; the unit
      # leaves the variable out, so the generation's script runs.
      #
      # The key comes from the unit, not from /home: systemd names the
      # directory of the unit's credentials in CREDENTIALS_DIRECTORY, and the
      # script refuses to run without it rather than guess a path.
      compare = pkgs.writeShellApplication {
        name = "television-hook-compare";
        runtimeInputs = [ ];
        text = ''
          : "''${CREDENTIALS_DIRECTORY:?the unit carries no credentials: LoadCredential is missing from it}"
          apply="''${TELEVISION_APPLY-${apply}/bin/television-apply}"
          arguments=(--host "${cfg.host}" --identity "$CREDENTIALS_DIRECTORY/ssh_key")
          set +e
          reading="$("$apply" --check "''${arguments[@]}" 2>&1)"
          status=$?
          set -e
          if (( status == 0 )); then
            printf 'the television carries what this generation carries\n%s\n' "$reading"
            exit 0
          fi
          case "$reading" in
            *"no SSH answer from"*)
              printf 'the television does not answer (switched off, or its network is down): nothing to compare\n'
              exit 0
              ;;
          esac
          printf 'the television differs from this generation, applying it:\n%s\n' "$reading"
          "$apply" "''${arguments[@]}"
        '';
      };
    in
    {
      options.services.television-hook = {
        enable = lib.mkEnableOption ''
          the television kept as this generation declares it: every ten minutes
          its boot hook, firewall rules, SSH daemon, key file and the entry of
          its certificate authority in the database of the set's browser are
          compared with this generation through the script of
          pkgs/television, and a difference is applied from here
        '';

        host = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = dnsLocal.hostRecords.television;
          description = "The television's address (hostRecords.television by default).";
        };

        sshIdentity = lib.mkOption {
          type = lib.types.nonEmptyStr;
          default = "/home/lars/.ssh/id_ed25519";
          description = ''
            The private SSH key of evo-x2 that the television's key file names
            (pkgs/television puts its public half there), with its .pub file
            beside it. PID 1 loads both into the unit as its credentials
            (LoadCredential): the unit runs under a user of its own and never
            reads under /home.
          '';
        };

        interval = lib.mkOption {
          type = lib.types.strMatching "[0-9]+(s|min|h)";
          default = "10min";
          description = ''
            How often the television is compared with this generation. It is
            also the longest time a hook that failed at a boot stays unapplied.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        systemd.services.${unit} = {
          inherit onFailure;
          description = "Keep the television as this generation declares it: its boot hook applied, or applied from here";
          after = [ "network-online.target" ];
          wants = [ "network-online.target" ];
          serviceConfig = lib.mkMerge [
            {
              # Merged outside harden{}: its guard refuses lifecycle keys inside a fragment.
              Type = "oneshot";
              ExecStart = "${compare}/bin/television-hook-compare";
            }
            (harden {
              # No privilege and no fixed name: a user for the length of the
              # run, the two halves of the key as the only files that are not
              # the generation's, /home closed (harden's default) and the host
              # read-only outside the unit's private /tmp, as DynamicUser
              # implies anyway. The unit is an SSH client.
              DynamicUser = true;
              LoadCredential = [
                "ssh_key:${cfg.sshIdentity}"
                "ssh_key.pub:${cfg.sshIdentity}.pub"
              ];
              ProtectSystem = "strict";
              MemoryMax = "256M";
            })
            (serviceOneshotDefaults { })
            ioTier.background
          ];
        };

        systemd.timers.${unit} = {
          description = "Compare the television with this generation";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "5min";
            OnUnitActiveSec = cfg.interval;
            AccuracySec = "1min";
          };
        };
      };
    };
}
