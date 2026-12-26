# Eval guards for touchbase and business-networking (2026-12-24).
#
# WHY: both services hand flags and files between a locked upstream package
# and the units this tree renders, and no eval sees a flag renamed in that
# package (the DNS failover probe named a binary bind 9.20 no longer ships).
# The checks read the HOST config (never a drifted copy), following the
# paperless-facts-guards pattern.
#
#   touchbase-units: the daemon starts in a dry run by option and by flag,
#     through the arming gate, with the upload binary on its command line,
#     the sender out of its environment, the state directory closed, the
#     AI route and its client, and the backup as the database's owner on
#     its slot.
#
#   touchbase-cli: the locked packages' binaries name the verbs and flags
#     the units pass.
#
#   business-networking-units: the dashboard listens on loopback as the
#     primary user over its two CSV files, behind the protected vHost and
#     the local name, with the path unit and the try-restart beside it.
#
#   business-networking-cli: the locked binary renders its routes with the
#     flags the unit passes.
{ inputs, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      system,
      ...
    }:
    lib.mkIf (system == "x86_64-linux") {
      checks.touchbase-units =
        let
          host = inputs.self.nixosConfigurations.evo-x2.config;
          cfg = host.services.touchbase;
          unit = host.systemd.services.touchbase;
          svc = unit.serviceConfig;
          env = unit.environment;
          backupUnit = "touchbase-backup";
          backupSvc = host.systemd.services.${backupUnit}.serviceConfig;
          backupTimer = host.systemd.timers.${backupUnit}.timerConfig;
          entry = host.services.integration.touchbase;
          execStart = toString svc.ExecStart;
          execCondition = toString svc.ExecCondition;
          aiEnvFile = "/run/ai-meter-keys/touchbase.env";
          aiMeterPort = (import ../../../lib/default.nix lib).ports.ai-meter;

          # The gate script on the unit's ExecCondition line: its first word.
          # Read at BUILD time (an input of the check), never with
          # builtins.readFile at eval time: that makes a check depend on a
          # store path the walk cannot restore (2026-12-22).
          gatePath =
            let
              first = lib.head (lib.splitString " " execCondition);
            in
            lib.removeSuffix "'" (lib.removePrefix "'" first);

          pin =
            cond: msg:
            lib.optionalString (!cond) ''
              printf '%s\n' ${lib.escapeShellArg "FAIL: ${msg}"} >&2
              exit 1
            '';
          pins =
            pin cfg.enable "touchbase is disabled on evo-x2: no touchpoint is planned or gated"
            + pin (lib.hasInfix " daemon " " ${execStart} ") "the unit must start the daemon verb of the package"
            +
              pin (cfg.dryRun == lib.hasInfix "--dry-run" execStart)
                "services.touchbase.dryRun and the --dry-run flag on the unit disagree: one of the two was changed alone"
            + pin (lib.hasInfix "/bin/pingen-spike" execStart) "the unit no longer names the pingen-spike binary by store path (the PATH of a unit is not the system's)"
            + pin (lib.hasInfix "/bin/touchbase-arming-gate" execCondition) "the unit lost its arming gate (ExecCondition): an armed unit would start without its credentials"
            +
              pin (!(env ? TOUCHBASE_SENDER_NAME) && !(env ? TOUCHBASE_SENDER_LINES))
                "the sender block is in the unit environment again: a postal address must come from the secret file, never from Nix (public repository, world-readable unit file)"
            + pin (
              env.TOUCHBASE_DB or null == "/var/lib/touchbase/touchbase.db"
            ) "the daemon and the nightly copy disagree on the database path (TOUCHBASE_DB)"
            + pin (svc.User == "touchbase") "the daemon must run as its service account"
            + pin (
              svc.StateDirectoryMode == "0700"
            ) "the state directory must be closed (names, addresses and letter drafts)"
            +
              pin
                (
                  lib.toList svc.StateDirectory == [
                    "touchbase"
                    "touchbase/staging"
                  ]
                )
                "the staging directory is not a state directory: a ReadWritePaths entry that nothing creates keeps the unit skipped on a first start (inactive, exec-condition)"
            + pin (
              svc.ProtectSystem == "strict"
            ) "the daemon must run under a read-only system (upstream's own hardening)"
            + pin (
              svc.ReadWritePaths == [
                "/var/lib/touchbase"
                "/var/lib/touchbase/staging"
              ]
            ) "the daemon writes anywhere but its state directory and its staging directory"
            + pin (svc.Restart == "always") "the daemon must restart on every exit (the tree's service default)"
            + pin (
              unit.startLimitBurst == 5 && unit.startLimitIntervalSec == 300
            ) "the start limit must stay 5 starts per 300 s"
            + pin (lib.length unit.onFailure > 0) "a failed daemon reaches no alert route (OnFailure)"
            + pin (lib.elem "ai-meter.service" unit.wants) "the daemon no longer wants the proxy its AI calls ride"
            + pin (lib.elem "ai-meter-keys.service" unit.after) "the daemon is no longer ordered after the key mint that writes its AI key file"
            + pin (
              host.services.ai-meter.clients ? touchbase
            ) "touchbase is not a client of ai-meter: its AI calls would be unmetered or refused"
            + pin (
              host.services.ai-meter.clients.touchbase.envKey == "TOUCHBASE_AI_API_KEY"
            ) "the metered client writes a key under another name than the daemon reads"
            + pin (lib.elem aiEnvFile (lib.toList svc.EnvironmentFile)) "the unit no longer reads the minted AI key file"
            + pin (
              env.TOUCHBASE_AI_MODEL or null != null
            ) "the AI route names no model: the daemon would hold at the gate forever"
            + pin (lib.hasPrefix "http://127.0.0.1:${toString aiMeterPort}/" (
              env.TOUCHBASE_AI_BASE_URL or ""
            )) "the AI route must be the loopback proxy"
            + pin cfg.backup.enable "the nightly copy of the touchbase event store is disabled on evo-x2"
            +
              pin (backupSvc.User == "touchbase")
                "the copy must run as the database's owner (2026-12-15: as root it fails on a closed write-ahead-log database)"
            + pin (
              backupTimer.OnCalendar == "*-*-* 02:20:00"
            ) "the copy left its slot (02:20, between browser-history and audiblesync)"
            + pin (backupTimer.OnBootSec == "10min") "the copy's timer lost OnBootSec = 10min"
            + pin (backupTimer.Persistent == true) "the copy's timer must be Persistent"
            + pin (
              entry.subdomain == null && entry.vHost.layer == "none"
            ) "touchbase listens nowhere: its registry entry must carry no vHost"
            + pin entry.monitored "the daemon is not in the liveness metric set"
            + pin (
              entry.backup.directory == "/mnt/pool/backups/touchbase"
              && entry.backup.filePattern == "touchbase-db-*.sqlite"
            ) "the freshness row no longer matches the copy's directory and file names";
        in
        pkgs.runCommand "touchbase-units" { inherit gatePath; } ''
          ${pins}
          # The gate must read every credential key and refuse a PLACEHOLDER.
          for key in TOUCHBASE_SENDER_NAME TOUCHBASE_SENDER_LINES PINGEN2_CLIENT_ID PINGEN2_CLIENT_SECRET PINGEN2_ORGANISATION_ID TOUCHBASE_AI_API_KEY PLACEHOLDER; do
            grep -q "$key" "$gatePath" || { echo "FAIL: the arming gate no longer names $key" >&2; exit 1; }
          done
          touch $out
        '';

      checks.touchbase-cli =
        let
          host = inputs.self.nixosConfigurations.evo-x2.config;
          daemon = host.services.touchbase.package;
          pingen = lib.removeSuffix "/bin/pingen-spike" (
            lib.head (
              lib.filter (arg: lib.hasSuffix "/bin/pingen-spike" arg) (
                lib.splitString " " (toString host.systemd.services.touchbase.serviceConfig.ExecStart)
              )
            )
          );
        in
        pkgs.runCommand "touchbase-cli" { } ''
          fail() { echo "FAIL: $*" >&2; exit 1; }
          # A help flag ends in a non-zero status in both CLIs (Go's flag
          # package answers ErrHelp with 2), so the text goes to a file
          # first and the pipeline never carries that status.
          daemon="${daemon}/bin/touchbase"
          "$daemon" --help > "$TMPDIR/help" 2>&1 || true
          grep -qw daemon "$TMPDIR/help" || fail "the locked package has no daemon verb (the unit cannot start)"
          "$daemon" daemon --help > "$TMPDIR/daemon-help" 2>&1 || true
          for flag in --dry-run --staging-dir --poll-seconds --pingen-cli; do
            grep -q -- "$flag" "$TMPDIR/daemon-help" || fail "daemon lost $flag (the unit passes it)"
          done
          "${pingen}/bin/pingen-spike" create-batch --help > "$TMPDIR/pingen-help" 2>&1 || true
          grep -q -- '--dir' "$TMPDIR/pingen-help" || fail "pingen-spike create-batch lost --dir (the daemon's upload step calls it)"
          touch $out
        '';

      checks.business-networking-units =
        let
          host = inputs.self.nixosConfigurations.evo-x2.config;
          cfg = host.services.business-networking;
          unit = host.systemd.services.business-networking;
          svc = unit.serviceConfig;
          path = host.systemd.paths.business-networking-refresh;
          refresh = toString host.systemd.services.business-networking-refresh.serviceConfig.ExecStart;
          entry = host.services.integration.business-networking;
          inherit (import ../../../platforms/common/dns-local.nix) localSubdomains;
          dataDir = "/home/${host.users.primaryUser}/projects/business-networking";
          execStart = toString svc.ExecStart;

          pin =
            cond: msg:
            lib.optionalString (!cond) ''
              printf '%s\n' ${lib.escapeShellArg "FAIL: ${msg}"} >&2
              exit 1
            '';
          pins =
            pin cfg.enable "business-networking is disabled on evo-x2: the bn dashboard is gone"
            + pin (lib.hasInfix " web " " ${execStart} ") "the unit must start the web verb of the package"
            + pin (lib.hasInfix "--addr 127.0.0.1:${toString cfg.port}" execStart) "the dashboard no longer listens on 127.0.0.1 on its registry port"
            +
              pin
                (
                  !builtins.any (flag: lib.hasInfix "${flag} " " ${execStart} ") [
                    "--allow-lan"
                    "--token"
                    "--open"
                    "--check"
                    "--contacts"
                    "--prospects"
                  ]
                )
                "the unit must pass none of --allow-lan, --token, --open, --check, --contacts and --prospects (loopback behind the proxy, the proxy signs users in, no browser to open, and a CSV path that is missing fails the start where bn's bare default is an empty table)"
            + pin (
              svc.User == host.users.primaryUser
            ) "the dashboard must run as the primary user: the CSVs are that user's files (0600)"
            +
              pin (svc.WorkingDirectory == cfg.dataDir)
                "the unit's working directory must be the checkout: bn reads contacts.csv and prospects.csv beside it"
            + pin (
              svc.ProtectHome == "read-only" && svc.ProtectSystem == "strict"
            ) "the dashboard must read the checkout under a read-only home and write nothing"
            + pin (
              svc.Restart == "always"
            ) "the dashboard must restart on every exit (the tree's service default)"
            + pin (
              unit.startLimitBurst == 5 && unit.startLimitIntervalSec == 300
            ) "the start limit must stay 5 starts per 300 s"
            + pin (lib.length unit.onFailure > 0) "a failed dashboard reaches no alert route (OnFailure)"
            + pin (
              path.pathConfig.PathModified == [
                "${dataDir}/contacts.csv"
                "${dataDir}/prospects.csv"
              ]
            ) "the path unit no longer watches the two CSV files: the page would go stale without a word"
            + pin (
              path.pathConfig.Unit == "business-networking-refresh.service"
            ) "the path unit must trigger the restart unit"
            + pin (lib.hasInfix " try-restart business-networking.service" refresh) "the restart unit must try-restart the dashboard (a plain restart would start one the owner stopped by hand)"
            + pin (entry.subdomain == "bn") "the registry entry lost its subdomain: no vHost, no DNS name"
            + pin (entry.port == cfg.port) "the registry entry and the service disagree on the port"
            +
              pin (entry.vHost.layer == "protected")
                "the vHost must stay protected (the dashboard has no sign-in of its own and shows third-party data)"
            + pin (
              entry.homepage != null && entry.homepage.icon != null
            ) "the registry entry lost its dashboard tile or its icon"
            + pin (lib.length entry.checks == 2) "the registry entry must carry the two page checks"
            + pin entry.monitored "the dashboard is not in the liveness metric set"
            + pin (lib.elem "bn" localSubdomains) "bn is missing from the local subdomains: dnsblockd cannot resolve the vHost"
            + pin (
              host.services.catalog.business-networking.port == cfg.port
            ) "the catalog entry and the service disagree on the port";
        in
        pkgs.runCommand "business-networking-units" { } ''
          ${pins}
          touch $out
        '';

      checks.business-networking-cli =
        let
          host = inputs.self.nixosConfigurations.evo-x2.config;
          package = host.services.business-networking.package;
          port = toString host.services.business-networking.port;
        in
        pkgs.runCommand "business-networking-cli" { } ''
          fail() { echo "FAIL: $*" >&2; exit 1; }
          bin="${package}/bin/bn"
          # The unit's own call, on a check that renders every route and
          # binds nothing, from an empty directory: bn's bare defaults are
          # missing there, which it answers with empty tables, and the
          # check still passes. (A help flag ends in a non-zero status in
          # Go's flag package, so help text is no proof that a flag is
          # taken.)
          (cd "$TMPDIR" && "$bin" web --check --addr 127.0.0.1:${port}) \
            || fail "bn web refuses the call the unit makes (web --addr on loopback) from a directory without CSV files"
          # Why the unit names no file: a path that is passed and missing
          # is a hard error upstream (a flag typo must never read as "no
          # data"). Should this leg fail, upstream has changed: read
          # cmd/bn/web_serve.go (loadTable) and the module's ExecStart
          # comment again before touching either.
          if (cd "$TMPDIR" && "$bin" web --check --contacts "$TMPDIR/absent.csv" --addr 127.0.0.1:${port}) \
            > "$TMPDIR/explicit.out" 2>&1; then
            fail "bn web now accepts an explicit CSV path that does not exist: the reason the unit names no file is gone"
          fi
          grep -q 'cannot open' "$TMPDIR/explicit.out" || fail "the missing-file refusal of bn web changed its wording: $TMPDIR/explicit.out"
          touch $out
        '';
    };
}
