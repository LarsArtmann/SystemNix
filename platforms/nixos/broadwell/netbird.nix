# NetBird on broadwell, a client of the owner's mesh (owner, 2026-12-17: "is
# the laptop registered in netbird? because it should"). Runbook:
# docs/services/broadwell.md, "NetBird".
#
# Why: this machine is one of the owner's, and the others are peers of one
# NetBird mesh (evo-x2, the control plane on the pbx server): a peer is
# reached under its mesh address from every other peer, wherever that one is.
# The dashboard's list of peers says so too.
#
# What it takes: an enrollment key, and only the owner can mint one
# (docs/services/net-vpn.md: "Enrollment is OWNER-ONLY"). Until the file with
# it exists and is encrypted for this host, the daemon runs and is no peer.
#
# How it is built: the nixpkgs module (services.netbird.clients.broadwell),
# with what evo-x2's and the Pi's module learned
# (modules/nixos/services/netbird.nix, docs/services/net-vpn.md). That one
# is not imported here: it needs services.catalog, lib/default.nix and
# late-applications.target, and this host's module list is thin on purpose
# (systems/broadwell-modules.nix). Four things are the laptop's own:
#
#   the key        arms the LOGIN alone. The daemon is declared as soon as
#                  this module is enabled; the secret, and with it the login
#                  unit, only once the file carries the age recipient
#                  .sops.yaml binds to `&broadwell` (sops-nix installs every
#                  declared secret in one transaction, so a file this host
#                  cannot decrypt would fail the activation). So the key's
#                  file can go once the machine is enrolled: the daemon keeps
#                  its identity in its state directory.
#   the boot       does not wait for the login, and an unreachable
#                  management server leaves no failed unit behind. The login
#                  is wanted by multi-user.target and ordered after it, as
#                  on evo-x2 (systemd 261.3 never queued it from the daemon's
#                  wants-directory). The script there waits without end until
#                  the daemon says Connected or NeedsLogin (2026-10-17: a boot
#                  sat "waiting"); this one waits loginWaitSeconds, then
#                  exits 75 and systemd tries again (Restart = on-failure, no
#                  start limit), which is the state "activating", not
#                  "failed". TimeoutStartSec = 2min stays behind it as the
#                  bound of the `up` itself.
#   the watch      keeps the machine a peer once it is one. A timer runs a
#                  short script ten minutes after the boot and then every
#                  five minutes: a machine the control plane no longer
#                  knows gets the login started again (a key armed) or an
#                  alert in the journal (none); a machine enrolled and not
#                  connected for three runs in a row gets its daemon
#                  restarted, at most once an hour (2026-10-17: evo-x2's
#                  unit ran eight hours with the management stream lost).
#                  There is no push alert: this box has no channel to one,
#                  and a peer that is off could not send it anyway.
#   the network    of the mesh changes nothing here. This box does not leave
#                  the LAN, and the dashboard hands clients that LAN as a
#                  route and its resolver as DNS (docs/services/net-vpn.md:
#                  the `lan` network and the nameserver group): a detour
#                  through evo-x2 at best. `DisableClientRoutes` and
#                  `DisableDNS` are in the client's configuration, so its
#                  routes and /etc/resolv.conf stay the `broadwell-lan`
#                  profile's (which scripts/broadwell-verify.sh pins in its
#                  `network` section).
#   what a peer may do  is the dashboard's (its ACL policies), not this
#                  module's.
#
# What proves it: tests/test-broadwell-config.nix pins the arming rule, the
# unenrolled and the enrolled shape; tests/test-broadwell-netbird.nix boots
# an enrolled-looking machine with no management server to reach: the boot
# does not wait, the login retries and no unit fails, and the watch's
# decisions are taken on a daemon's words handed to it; the `netbird` section
# of scripts/broadwell-verify.sh proves it on the laptop.
{
  config,
  lib,
  options,
  pkgs,
  ...
}:
let
  cfg = config.broadwell.netbird;

  # The client's name, as evo-x2's is `evox2` and the Pi's `rpi3`: it names
  # the units, the interface and the peer in the dashboard. A constant, not
  # an option: the names of the options this module defines are read while
  # the module system collects them, and one built from another option's
  # value is a cycle (2026-12-17: "infinite recursion").
  name = "broadwell";
  daemon = "netbird-${name}";
  login = "${daemon}-login";
  # systemd.services is keyed by a unit's name without its suffix; the two
  # options carry the suffix (what systemctl and the scripts are given).
  unit = "${daemon}.service";
  loginUnit = "${login}.service";
  interface = "nb-${name}";
  watch = "${daemon}-watch";
  # The same rule for the suffix as above.
  watchUnit = "${watch}.service";
  watchTimer = "${watch}.timer";

  # What keeps the machine a peer once the login made it one. The daemon's
  # own word is `.daemonStatus` of `status --json`; "enrolled" is read as
  # scripts/broadwell-verify.sh reads it (the stored configuration names the
  # control plane). A test hands the script what the daemon would say, as a
  # file, and runs it once without one. The client is named by its store
  # path: a system service's PATH is not the system's, and on the bare name
  # the watch found nothing, read no state and restarted a connected daemon
  # once an hour for four hours (2026-12-18). A state it cannot read is
  # neither a lost connection nor a reason to restart: the run fails, so
  # that verify and a failed unit show it, and nothing is counted. Alerts
  # go to the journal with priority err (`<3>`, which the journal's stream
  # protocol reads on a service's stdout).
  watchScript = pkgs.writeShellApplication {
    name = watch;
    runtimeInputs = [ pkgs.jq ];
    text = ''
      client=${lib.getExe client.wrapper}
      daemon_unit=${unit}
      login_unit=${loginUnit}
      control_plane=${cfg.managementUrl}
      armed=${if cfg.armed then "true" else "false"}
      state_dir=/var/lib/${daemon}/watch
      misses_before_restart=3
      restart_cooldown_seconds=3300

      say() { printf 'NetBird watch: %s\n' "$*"; }
      alert() { printf '<3>NetBird watch: ALERT: %s\n' "$*"; }
      count() { cat "$1" 2>/dev/null || echo 0; }
      # What count() read, as a number: anything else is 0.
      number_or_zero() {
        if [[ $1 =~ ^[0-9]+$ ]]; then echo "$1"; else echo 0; fi
      }

      status="$($client status --json 2>/dev/null || true)"
      if [ "$#" -eq 1 ]; then status="$(cat "$1")"; fi
      state="$(jq -r '.daemonStatus // ""' <<<"$status" 2>/dev/null || true)"
      stored="$(jq -r '.ManagementURL | if type == "object" then "\(.Scheme)://\(.Host)" else tostring end' /var/lib/${daemon}/config.json 2>/dev/null | sed -E 's#^(https://[^/]+):443$#\1#' || true)"
      if [ "$armed" = true ]; then where_login="; the login unit's work"; else where_login=""; fi

      if [ -z "$state" ]; then
        alert "the daemon's state could not be read ($client status --json named none): nothing is counted, and the daemon is left alone"
        exit 1
      fi

      mkdir -p "$state_dir"
      # What this run read, for the next verify: the watch's own answer is
      # the only proof that it can read the daemon at all.
      echo "$state" >"$state_dir/state"
      date +%s >"$state_dir/last-run"
      misses="$(number_or_zero "$(count "$state_dir/misses")")"

      if [ "$state" = Connected ]; then
        if [ "$misses" -gt 0 ]; then say "connected again, after $misses run(s) without a connection"; fi
        echo 0 >"$state_dir/misses"
        exit 0
      fi

      if [ "$stored" != "$control_plane" ]; then
        say "not connected ($state): this machine was never logged in at $control_plane$where_login"
        exit 0
      fi

      case "$state" in
      NeedsLogin | LoginFailed | SessionExpired)
        if [ "$armed" = true ]; then
          say "the control plane asks for a login again ($state): the login unit is started"
          systemctl start --no-block "$login_unit"
        else
          alert "the control plane asks for a login again ($state), and no enrollment key is armed: the owner must enroll this machine again (docs/services/broadwell.md, NetBird, To enroll the machine again)"
        fi
        echo 0 >"$state_dir/misses"
        exit 0
        ;;
      esac

      misses=$((misses + 1))
      echo "$misses" >"$state_dir/misses"
      last_restart="$(number_or_zero "$(count "$state_dir/last-restart")")"
      if [ "$misses" -ge "$misses_before_restart" ] && [ "$(( $(date +%s) - last_restart ))" -ge "$restart_cooldown_seconds" ]; then
        alert "no connection for $misses runs in a row ($state): the daemon is restarted"
        echo 0 >"$state_dir/misses"
        date +%s >"$state_dir/last-restart"
        systemctl restart "$daemon_unit"
      else
        say "not connected ($state), run $misses: the daemon is restarted after $misses_before_restart runs in a row, at most once an hour"
      fi
    '';
  };

  client = config.services.netbird.clients.${name};
  setupKeyFile = ../../../platforms/nixos/secrets/netbird-broadwell.yaml;
  # Who may decrypt a file, read without a key: the parser both arming rules
  # of this platform share.
  sopsRecipients = import ./sops-recipients.nix;

  # systemd's EX_TEMPFAIL: "not yet", the one exit code that means no fault.
  notYet = 75;
in
{
  options.broadwell.netbird = {
    enable = lib.mkEnableOption "the NetBird client on broadwell (this laptop as a peer of the owner's mesh)";

    managementUrl = lib.mkOption {
      type = lib.types.str;
      default = "https://netbird.larsartmann.cloud";
      description = ''
        The control plane this client logs in at: the self-hosted one on the
        pbx server (docs/services/net-vpn.md; evo-x2's module names the same
        one). It rides NB_MANAGEMENT_URL, never the client's configuration:
        netbird 0.80 and later read a string there as a URL object and crash
        at startup (evo-x2, 2026-10-06).
      '';
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 51820;
      description = "The UDP port the client listens on (NetBird's own default; no other WireGuard runs on this box).";
    };

    useMeshNetwork = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether this machine takes what the dashboard hands its clients: the
        mesh's routes, and its DNS. Off, the client's configuration carries
        `DisableClientRoutes` and `DisableDNS` (what `netbird up
        --disable-client-routes --disable-dns` would set). This box is in the
        LAN the mesh routes to, by its own cable, and its resolvers are the
        dnsblockd nodes already: a mesh route for that network would be a
        detour through evo-x2 at best, and NetBird's DNS would rewrite
        /etc/resolv.conf, which the `network` section of
        scripts/broadwell-verify.sh pins to the `broadwell-lan` profile.
        Read that section again before this is turned on.
      '';
    };

    setupKeyFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = if builtins.pathExists setupKeyFile then setupKeyFile else null;
      description = ''
        The encrypted file holding the enrollment key (`netbird_setup_key`),
        or null: before the owner has minted one, and after it is retired.
      '';
    };

    armed = lib.mkOption {
      type = lib.types.bool;
      readOnly = true;
      default =
        cfg.setupKeyFile != null
        && config.broadwell.crush.ageRecipient != ""
        && builtins.elem config.broadwell.crush.ageRecipient (sopsRecipients.ofFile cfg.setupKeyFile);
      description = ''
        True once the setup key file exists and carries the age recipient
        .sops.yaml binds to `&broadwell`. The secret and the login unit are
        declared only then: sops-nix installs every declared secret in one
        transaction, so a file this host cannot decrypt would fail the
        activation.
      '';
    };

    setupKeyPath = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = config.sops.secrets.netbird_setup_key.path or "/run/secrets/netbird_setup_key";
      description = "Where sops-nix renders the enrollment key (once armed).";
    };

    unit = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = unit;
      description = "The daemon's unit.";
    };

    loginUnit = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = loginUnit;
      description = "The login's unit (once armed).";
    };

    watchUnit = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = watchUnit;
      description = "The watchdog's unit: run by its timer, it keeps this machine a peer.";
    };

    watchTimer = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = watchTimer;
      description = "The watchdog's timer (ten minutes after the boot, then every five minutes).";
    };

    clientExe = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = lib.getExe client.wrapper;
      description = ''
        The client's executable, by its store path: what the login and the
        watchdog run. Never a bare name: a system service's PATH holds a few
        packages of nixpkgs and not the system's.
      '';
    };

    watchScript = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      default = watchScript;
      description = "The watchdog's script; its `text` is what the config check reads.";
    };

    interface = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = interface;
      description = "The mesh interface this client brings up (`nb-broadwell`).";
    };

    loginWaitSeconds = lib.mkOption {
      type = lib.types.ints.positive;
      default = 100;
      description = ''
        How long one login attempt waits for the daemon to say whether it is
        connected or needs a login (the daemon needs the management server
        for that answer). Past it the attempt ends "not yet" and is tried
        again half a minute later. A test shortens it
        (tests/test-broadwell-netbird.nix).
      '';
    };
  };

  # Fixed names, and none built from another option's value: the module
  # system reads the names of what a module defines while it collects them,
  # and `optionalAttrs cfg.armed { ... }` beside the rest was "infinite
  # recursion" (2026-12-17). A condition on the configuration (`cfg.armed`)
  # belongs to a value: `mkIf`, or `optionalAttrs` one level down. A
  # condition on the module list (`options ? sops`) may name an attribute,
  # the way default.nix and forgejo-runner.nix do it; an empty attrset is no
  # definition of nothing, but one of the option it names (2026-12-18).
  config = lib.mkIf cfg.enable (
    {
      services.netbird = {
        clients.${name} = {
          port = cfg.port;
          environment.NB_MANAGEMENT_URL = cfg.managementUrl;
          config = lib.optionalAttrs (!cfg.useMeshNetwork) {
            DisableClientRoutes = true;
            DisableDNS = true;
          };
          login = {
            enable = cfg.armed;
            setupKeyFile = lib.mkIf cfg.armed cfg.setupKeyPath;
          };
        };
        # evo-x2 is a peer on this LAN: its packets arrive with a mesh
        # address on the wired device, which a strict reverse-path check
        # would drop (the same setting the Pi's client runs with).
        useRoutingFeatures = "client";
      };

      systemd.services.${login} = lib.mkIf cfg.armed {
        description = "Log broadwell into NetBird (once, from the enrollment key; a no-op once it is a peer)";
        # Wanted by the target itself and ordered after it, as on evo-x2:
        # from the daemon's wants-directory systemd 261.3 never queued it.
        wantedBy = lib.mkForce [ "multi-user.target" ];
        after = [
          unit
          "multi-user.target"
        ];
        # No start limit: a control plane that stays away for an hour costs
        # twenty attempts, and the twenty-first must still be made. The
        # interval belongs to [Unit]; in [Service] systemd 261 ignores it,
        # and the VM test read the default 10 s there (2026-12-18).
        unitConfig.StartLimitIntervalSec = 0;
        serviceConfig = {
          # Type is nixpkgs' (oneshot). Inactive after a success, so nothing
          # runs again until a reboot (the daemon keeps its login by itself).
          RemainAfterExit = lib.mkForce false;
          # The bound of `up` itself; the wait before it is the script's own.
          TimeoutStartSec = "2min";
          # "Not yet" (no management server answers) and a refused key are
          # tried again: the unit is then "activating", never "failed".
          Restart = "on-failure";
          RestartSec = "30";
        };
        # The nixpkgs script with the wait bounded, and with every state that
        # needs a login treated as one (there: NeedsLogin alone).
        script = lib.mkForce ''
          status() { '${lib.getExe client.wrapper}' status 2>&1 || :; }
          deadline=$((SECONDS + ${toString cfg.loginWaitSeconds}))
          until status | grep --quiet ': Connected\|NeedsLogin\|LoginFailed\|SessionExpired'; do
            if (( SECONDS >= deadline )); then
              echo "NetBird: after $SECONDS s the daemon says neither Connected nor NeedsLogin (no management server answers yet); the next attempt follows"
              exit ${toString notYet}
            fi
            sleep 2
          done
          if ! status | grep --quiet ': Connected'; then
            '${lib.getExe client.wrapper}' up
          fi
        '';
      };

      systemd.services.${watch} = {
        description = "Keep broadwell a peer of the mesh (count a lost connection, start the login, restart the daemon)";
        after = [ unit ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = lib.getExe watchScript;
          # A oneshot has no bound by default, and a read that hangs would
          # hold the unit (and every later run) for good.
          TimeoutStartSec = "60s";
        };
      };

      systemd.timers.${watch} = {
        description = "Ten minutes after the boot, then every five minutes: is broadwell still a peer of the mesh";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          # The first run leaves the boot's own login attempts alone.
          OnBootSec = "10min";
          OnUnitActiveSec = "5min";
          AccuracySec = "30s";
        };
      };
    }
    // lib.optionalAttrs (options ? sops) {
      # Inside the `mkIf`, as forgejo-runner.nix has it: beside it these
      # lines were a module of their own, and the system that was armed
      # declared no secret.
      sops.secrets = lib.optionalAttrs cfg.armed {
        netbird_setup_key = {
          sopsFile = cfg.setupKeyFile;
          key = "netbird_setup_key";
          mode = "0400";
        };
      };
    }
  );
}
