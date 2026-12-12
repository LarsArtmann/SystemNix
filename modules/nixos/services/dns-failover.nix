# DNS failover via Keepalived VRRP with DNS health tracking
_: {
  flake.nixosModules.dns-failover =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.services.dns-failover;
      inherit (lib) mkEnableOption mkOption types;
      interfaceDevice = "sys-subsystem-net-devices-${cfg.interface}.device";
      # keepalived drops to this account before it runs a check script (the
      # NixOS module's default `user`), and drops the whole script while
      # loading its config when the account does not exist: the instance then
      # runs untracked, as every generation before this account did.
      scriptUser = "keepalived_script";
      # One executable file. keepalived execs the script itself (no shell), so
      # a command line with `> /dev/null` in it hands those words to the probe
      # as arguments and the resolver's output lands in the journal. The probe
      # is dig with a bounded wait: bind.dnsutils ships no `host` binary (9.20)
      # and lib.getExe' builds that path without checking it, so the probe the
      # module used to name could never run.
      dnsProbe = pkgs.writeShellScript "dns-failover-chk-dns" ''
        exec ${lib.getExe' pkgs.bind.dnsutils "dig"} +time=2 +tries=1 +short google.com @127.0.0.1 >/dev/null 2>&1
      '';
    in
    {
      options.services.dns-failover = {
        enable = mkEnableOption "DNS failover via Keepalived VRRP";

        virtualIP = mkOption {
          type = types.nonEmptyStr;
          description = "Virtual IP address shared between DNS nodes (clients point to this)";
        };

        interface = mkOption {
          type = types.nonEmptyStr;
          description = "Network interface for VRRP advertisements and virtual IP";
        };

        priority = mkOption {
          type = types.ints.between 0 255;
          default = 100;
          description = "VRRP priority (higher = preferred master). Use 100 for primary, 50 for backup.";
        };

        routerID = mkOption {
          type = types.ints.between 0 255;
          default = 53;
          description = "VRRP router ID (must match on all nodes in the cluster)";
        };

        subnetPrefix = mkOption {
          type = types.ints.between 0 32;
          default = 24;
          description = "Subnet prefix length for the virtual IP";
        };

        passwordFile = mkOption {
          type = types.path;
          description = "Environment file containing VRRP_AUTH_PASSWORD=<password>. Use sops.templates to generate this.";
        };
      };

      config = lib.mkIf cfg.enable {
        users.groups.${scriptUser} = { };
        users.users.${scriptUser} = {
          isSystemUser = true;
          group = scriptUser;
          description = "Runs keepalived's VRRP check scripts";
        };

        systemd.services.keepalived = {
          after = [ interfaceDevice ];
          wants = [ interfaceDevice ];
        };

        services.keepalived = {
          enable = true;
          openFirewall = true;

          vrrpScripts.chk_dns = {
            script = toString dnsProbe;
            user = scriptUser;
            interval = 5;
            fall = 3;
            rise = 2;
          };

          vrrpInstances.VI_DNS = {
            state = if cfg.priority >= 100 then "MASTER" else "BACKUP";
            inherit (cfg) interface priority;
            virtualRouterId = cfg.routerID;
            noPreempt = cfg.priority < 100;

            virtualIps = [
              { addr = "${cfg.virtualIP}/${toString cfg.subnetPrefix}"; }
            ];

            trackScripts = [ "chk_dns" ];

            extraConfig = ''
              authentication {
                auth_type PASS
                auth_pass ''${VRRP_AUTH_PASSWORD}
              }
            '';
          };

          extraGlobalDefs = ''
            vrrp_garp_master_refresh 30
            vrrp_garp_master_refresh_repeat 2
          '';

          secretFile = cfg.passwordFile;
        };
      };
    };
}
