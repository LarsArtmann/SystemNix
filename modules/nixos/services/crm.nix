# Runbook: docs/services/crm.md
# Kith CRM — LarsArtmann's own event-sourced personal CRM (Go +
# go-cqrs-lite), replacing the Twenty docker-compose stack.
#
# DELEGATED 2026-11-08 (own-project upstreaming wave): the product
# deployment contract (options, the crm-server unit — loopback bind, the
# ledger/identity sqlite pair, auth flags, native OIDC + the bounded DNS
# gate, portable hardening) lives upstream —
# inputs.crm.nixosModules.default. SystemNix layers ONLY site specifics:
# the vendorHash shim, the primary-user identity, the sops API_TOKEN
# template, the Pocket ID client-secret bridge, pool backups, alarms, and
# the catalog/integration fan-out.
#
# Standing decisions carried by the layer:
#   - the LIVE journal stays at ~/.local/share/crm/ledger.db — NO data
#     migration on adoption (standing decision, crm repo deploy header;
#     a home-server move changes User=/paths only)
#   - NATIVE OIDC (2026-10-10), PASSKEYS OFF (2026-10-17): Pocket ID is
#     the ONLY sign-in method (Layer 1 in docs/agents/sso-dns.md). NO
#     DEGRADE PATH: an unreachable IdP or a missing client secret fails
#     the boot — Gatus catches the 502; fix Pocket ID and restart.
#     Escape hatches: the -api-token bearer surface stays outside the
#     session gate (CV sync keeps working), and
#     services.crm-server.auth.enable = false + redeploy lifts the gate.
#   - CUTOVER SEMANTICS: while services.twenty.enable is true, Twenty
#     keeps the crm.<domain> vHost and the dashboard tile; the Kith
#     serves loopback only (still monitored + backed up). Flipping
#     twenty.enable = false hands the subdomain over ATOMICALLY in the
#     same deploy (integration.nix keys vHosts by subdomain).
{ inputs, ... }:
{
  flake.nixosModules.crm =
    {
      config,
      options,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (import ../../../lib/default.nix lib)
        ports
        serviceOneshotDefaults
        harden
        serviceDefaults
        onFailure
        ioTier
        ;
      cfg = config.services.crm-server;
      domain = config.networking.domain;
      user = config.users.primaryUser;
      group = "users";
      # The LIVE journal directory (home, NOT StateDirectory — the standing
      # 2026-09-18 decision: the unit adopts the journal in place).
      stateDir = "/home/${user}/.local/share/crm";
      backupDir = "/mnt/pool/backups/crm";
      # Native OIDC (Pocket ID): clientId keys the provisioned Pocket ID
      # client AND the secret path the bridge reads; the provider key
      # "pocket-id" forms the callback route segment
      # /auth/oauth/pocket-id/callback (crm identity.go flag wiring).
      crmOidcClientId = "crm";
      # Where the crm-oidc-env bridge writes CRM_OIDC_CLIENT_SECRET (the
      # cv-oidc-env pattern: StateDirectory owns /var/lib/crm-oidc).
      oidcEnvFile = "/var/lib/crm-oidc/client-secret.env";
      # OIDC rides only when Pocket ID's provisioning layer is on (the cv
      # pattern): without it no client secret exists and the flags would
      # point at a client Pocket ID has never heard of.
      pocketIdProvisioned = config.services.pocket-id-config.provision.enable or false;
      # vendorHash shim lineage (full history in the git log of this file;
      # every re-pin was first-hand FOD evidence, never by hand):
      # k0Inp4g measured at the 2026-11-06 pin wave (5302527); RE-STALE at
      # the 2026-11-08 pin roll f32f4c0 (float-proof-20261108-172105.log,
      # spec k0Inp4g got EzVPIaj — the doc+module commits shifted the
      # vendored set through the module graph, the catalog-bump class).
      # RE-STALE 2026-11-11 roll to f2d1726: spec EzVPIaj, got shQ6i+l+
      # (pin-lift toplevel keep-going proof; the wave-1 close-out commits
      # shifted the vendored set again).
      # 2026-11-11 roll to e383ba9: the override is DROPPED — upstream now
      # bakes the correct hash at this rev (sha256-GcpvSz2l…, chased via
      # buildflow nix-hash-fix with 2/2 nix targets green; the lock-free
      # tip probe built the store path with no override).
      # Re-add ONLY via nix-hash-fix evidence.
      # RE-ADDED 2026-11-27 lock wave (first-hand keep-going evidence,
      # ~/.cache/deploy-fix/toplevel.log): crm@f51f732 spec oIX0rIbn (==
      # flake.nix:169 at the locked rev), got QwestxHh. The rev-independent
      # FOD class (module proxy re-resolves dep content): drop only when
      # upstream bakes QwestxHh (paste-upstream → push → re-lock).
      # RE-STALE 2026-12-03 lock wave to 8668f376 (first-hand keep-going
      # evidence, ~/.cache/build-fix-20261203/probe-2.log:88-90): spec
      # pcWcJixv, got xM7dLiQ5; applied with scripts/fod-hash-diff.sh.
      # RE-STALE 2026-12-04 lock wave to e28800cd (first-hand keep-going,
      # ~/.cache/build-fix-20261203/proof-2.log:209-211): spec xM7dLiQ5, got
      # g3YmwYiu; applied with scripts/fod-hash-diff.sh.
      # RE-STALE 2026-12-04 lock wave to 9b0666b2 (first-hand keep-going,
      # ~/.cache/build-fix-20261203/proof-4.log:271-273): spec g3YmwYiu, got
      # sE2pBty/; applied with scripts/fod-hash-diff.sh.
      # DROPPED 2026-12-05 at fbc165c+ (first-hand FOD evidence through this
      # consumption path, ~/.cache/deploy-unfree-fix/fod-build.log:261-263):
      # spec sE2pBty/, got xek6ggzA == the hash upstream bakes since c9e60ab,
      # so the shim would only duplicate it. Re-add ONLY via first-hand FOD
      # evidence.
      crmPkg = inputs.crm.packages.${pkgs.stdenv.hostPlatform.system}.default;
      twentyEnabled = config.services.twenty.enable or false;
      # crm-alarm-memory-budget body: the ledger must fit the unit's
      # cgroup budget, because the journal's page cache is charged to
      # crm-server itself. Reads only the unit's cgroup files and the
      # ledger's size; exit 0 PASS (or SKIP while the unit is not
      # running), 2 ALARM, 1 operational failure.
      crmMemoryBudgetCheck = pkgs.writeText "crm-memory-budget-check.py" ''
        import json
        import os
        import sys
        import time

        MIB = 1024.0 * 1024
        # Measured 2026-11-29 (deployed binary, cold reflink copy of the ledger,
        # 6G cap): boot plus the first minute peak at 3.2G for a 1.54G ledger.
        # Raised 2.5 -> 3.0 on 2026-12-03 per the parallel session's CV-replay
        # measurement (2.5 GiB heap = ~2.7x the then-ledger), queued in
        # docs/todo/stability.md (the deploy-pending crm row).
        PEAK_PER_LEDGER = 3.0
        # A healthy run reads 0. The 1 GiB run accumulated 36.5M reads +
        # 36.1M writes of 4 KB in 35 min.
        HIGH_EVENTS_ALARM = 100
        # Swap traffic RATE per second over the window since the previous run,
        # NOT the cumulative pswin+pswpout count: that count grows forever on
        # this box (the kernel parks the unit's cold pages in zram with no
        # cgroup pressure at all) and crossed the old fixed 10000-page threshold
        # ~2h after every start — the 2026-12-02..03 ten-minute false-alarm
        # storm (178k pages at 33h uptime while the budget stayed green:
        # MemoryPeak 3.38G, memory.high events 0). Measured healthy rate ~1.5
        # pages/s (178k pages over 33h); the 2026-11-29 thrash ran ~34k pages/s
        # (72.6M pages in 35 min), so 1000 sits ~600x above healthy and fires
        # within one 10-min window on a real thrash.
        SWAP_RATE_ALARM_PAGES_PER_SECOND = 1000
        # Storage traffic per second averaged over the window since the previous
        # run: a healthy cold start moves ~1.4G (2.4 MB/s across a 10 min window),
        # the 1 GiB run moved 288G in 35 min (about 140 MB/s).
        IO_RATE_ALARM_MB = 20
        MIN_WINDOW_SECONDS = 60


        def read_text(path):
            with open(path) as handle:
                return handle.read()


        def read_bytes_or_none(path):
            text = read_text(path).split()[0]
            if text == "max":
                return None
            return int(text)


        def memory_stat(cgroup, name):
            for line in read_text(os.path.join(cgroup, "memory.stat")).splitlines():
                key, _, value = line.partition(" ")
                if key == name:
                    return int(value)
            return 0


        def io_devices(cgroup):
            devices = []
            for line in read_text(os.path.join(cgroup, "io.stat")).splitlines():
                device = line.split()[0] if line.split() else ""
                if device and not device.startswith("#") and device not in devices:
                    devices.append(device)
            return devices


        def storage_bytes(cgroup, device):
            total = 0
            for line in read_text(os.path.join(cgroup, "io.stat")).splitlines():
                fields = line.split()
                if not fields or fields[0] != device:
                    continue
                for field in fields[1:]:
                    key, _, value = field.partition("=")
                    if key in ("rbytes", "wbytes"):
                        total += int(value)
            return total


        def gib(value):
            return "%.2fG" % (value / (1024.0 ** 3))


        def alarm(summary, fix):
            print("ALARM memory budget: " + summary)
            print("WHY   " + summary)
            print("FIX   " + fix)
            sys.exit(2)


        def window_rate(state_path, cgroup, swap_pages):
            """Storage MB/s and swap pages/s since the previous run; a rate is None without a baseline."""
            now = time.time()
            try:
                zram = read_text("/sys/block/zram0/dev").strip()
            except OSError:
                zram = None
            current = sum(storage_bytes(cgroup, device) for device in io_devices(cgroup))
            swap_io = storage_bytes(cgroup, zram) if zram else 0

            previous = None
            if os.path.exists(state_path):
                try:
                    with open(state_path) as handle:
                        previous = json.load(handle)
                except (OSError, ValueError):
                    previous = None

            os.makedirs(os.path.dirname(state_path), exist_ok=True)
            temporary = state_path + ".new"
            with open(temporary, "w") as handle:
                handle.write(json.dumps({"ts": now, "bytes": current, "swap_pages": swap_pages}))
            os.replace(temporary, state_path)

            if not isinstance(previous, dict) or "ts" not in previous or "bytes" not in previous:
                return current, swap_io, None, None

            elapsed = now - float(previous["ts"])
            moved = current - int(previous["bytes"])
            if elapsed < MIN_WINDOW_SECONDS or moved < 0:
                return current, swap_io, None, None

            swap_rate = None
            if isinstance(previous.get("swap_pages"), int):
                swap_moved = swap_pages - int(previous["swap_pages"])
                if swap_moved >= 0:
                    swap_rate = swap_moved / elapsed

            return current, swap_io, moved / MIB / elapsed, swap_rate


        def main(ledger, cgroup, state_path):
            if not os.path.isdir(cgroup):
                print("PASS memory budget: crm-server is not running, nothing to size (crm-liveness owns the outage)")
                return 0

            ledger_bytes = os.path.getsize(ledger)
            high = read_bytes_or_none(os.path.join(cgroup, "memory.high"))
            hard = read_bytes_or_none(os.path.join(cgroup, "memory.max"))
            budget = high if high is not None else hard
            need = int(ledger_bytes * PEAK_PER_LEDGER)
            anon = memory_stat(cgroup, "anon")
            file_cache = memory_stat(cgroup, "file")
            swap_pages = memory_stat(cgroup, "pswpin") + memory_stat(cgroup, "pswpout")
            events = dict(line.split() for line in read_text(os.path.join(cgroup, "memory.events")).splitlines())
            high_events = int(events.get("high", 0))
            storage, swap_io, rate, swap_rate = window_rate(state_path, cgroup, swap_pages)

            rate_text = "no baseline yet (first run after a start)" if rate is None else "%.1f MB/s" % rate
            swap_rate_text = "no rate baseline yet" if swap_rate is None else "%.1f pages/s" % swap_rate
            state = (
                "ledger %s, budget %s, need %s (%.1fx ledger), anon %s, file cache %s, "
                "memory.high events %d, swap pages %d (%s), storage %s (%s through zram), window rate %s"
                % (
                    gib(ledger_bytes),
                    gib(budget) if budget is not None else "unlimited",
                    gib(need),
                    PEAK_PER_LEDGER,
                    gib(anon),
                    gib(file_cache),
                    high_events,
                    swap_pages,
                    swap_rate_text,
                    gib(storage),
                    gib(swap_io),
                    rate_text,
                )
            )

            raise_budget = (
                "raise MemoryMax in modules/nixos/services/crm.nix (harden derives memory.high "
                "at 80% of it) and deploy; keep crm-server stopped until then if the root disk is pinned"
            )
            swap_rate_fix = (
                "if memory.high events or need > budget above point at the budget, raise MemoryMax in "
                "modules/nixos/services/crm.nix and deploy; with the budget green this rate is a "
                "re-read/rebuild loop, not a size problem (crm repo docs/ops/ALARMS.md swap-storm entry)"
            )

            if budget is not None and need > budget:
                alarm(
                    "the ledger needs %s but the unit's budget is %s (%s)" % (gib(need), gib(budget), state),
                    raise_budget,
                )

            if high_events >= HIGH_EVENTS_ALARM:
                alarm(
                    "%d memory.high events since start: the unit is throttling against its budget (%s)"
                    % (high_events, state),
                    raise_budget,
                )

            if swap_rate is not None and swap_rate >= SWAP_RATE_ALARM_PAGES_PER_SECOND:
                alarm(
                    "%.0f swap pages/s over the last window: the unit's heap is ping-ponging through zram (%s)"
                    % (swap_rate, state),
                    swap_rate_fix,
                )

            if rate is not None and rate >= IO_RATE_ALARM_MB:
                alarm(
                    "storage traffic is %s over the last window (alarm at %d MB/s): the journal is being "
                    "re-read or swapped instead of served from the page cache (%s)" % (rate_text, IO_RATE_ALARM_MB, state),
                    raise_budget,
                )

            if high_events > 0:
                print("WARN   %d memory.high events since start (alarm at %d)" % (high_events, HIGH_EVENTS_ALARM))

            print("PASS memory budget: " + state)
            return 0


        if len(sys.argv) != 3:
            print("usage: crm-memory-budget-check.py <ledger.db> <state-file>")
            sys.exit(1)

        try:
            sys.exit(
                main(
                    sys.argv[1],
                    "/sys/fs/cgroup/system.slice/crm-server.service",
                    sys.argv[2],
                )
            )
        except OSError as error:
            print("FAIL memory budget: %s" % error)
            sys.exit(1)
      '';
      # The projection's two scripts (T13): one config check and one run
      # script shared by every account's unit (the account is the argument).
      projectionConfigCheck = pkgs.writeShellApplication {
        name = "crm-carddav-projection-config-check";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gnugrep
        ];
        text = ''
          set -euo pipefail
          envFile=${config.sops.templates."crm-carddav-dav-env".path}
          if grep -q PLACEHOLDER "$envFile"; then
            echo "crm-carddav-projection: sops value still PLACEHOLDER" >&2
            echo "crm-carddav-projection: paste the bot:pim-sync DAV password into" >&2
            echo "crm-carddav-projection:   platforms/nixos/secrets/crm.yaml key crm_stalwart_dav_password (sops editor, never a command line)" >&2
            exit 1
          fi
        '';
      };
      projectionRun = pkgs.writeShellApplication {
        name = "crm-carddav-projection-run";
        runtimeInputs = [ pkgs.coreutils ];
        text = ''
          set -euo pipefail
          account="$1"
          if [ -z "$account" ]; then
            echo "crm-carddav-projection: usage: crm-carddav-projection-run <account>" >&2
            exit 1
          fi
          ${crmPkg}/bin/crm-server \
            -carddav-projection \
            -db ${stateDir}/ledger.db \
            -carddav-url ${cfg.carddavProjection.url} \
            -carddav-user "$CRM_CARDDAV_USER" \
            -carddav-in-account "$account"
          # Freshness metric (T13.2, flip step): best-effort textfile
          # write, one file per account; the collector group wiring is the
          # runbook's flip step 3 (btrfs-health precedent).
          metricDir=/var/lib/prometheus-node-exporter/textfile_collectors
          if [ -w "$metricDir" ] || [ -d "$metricDir" ]; then
            printf 'crm_projection_last_success_unix{account="%s"} %s\n' "$account" "$(date +%s)" \
              > "$metricDir/crm-carddav-projection-$account.prom" 2>/dev/null || true
          fi
        '';
      };
      projectionUnits = map (
        account: "crm-carddav-projection-${account}.service"
      ) cfg.carddavProjection.accounts;
      # T13: the Stalwart → journal people projection (sops, one unit and
      # one timer per account), the config of the sibling module in the
      # imports list: its units are generated, and the config literal
      # below already defines systemd.services as one whole attrset. Every
      # definition carries its own mkIf: a condition forced around the
      # whole block would read config while config is built.
      projectionConfig = {
        sops.secrets.crm_stalwart_dav_password = lib.mkIf cfg.carddavProjection.enable {
          sopsFile = ../../../platforms/nixos/secrets/crm.yaml;
          restartUnits = projectionUnits;
        };
        # The DAV login is a secret the owner keeps in sops: the pim-sync
        # DAV account the projection authenticates as. Declared here too,
        # so the projection stands on its own when pim-sync is off.
        sops.secrets.pim_sync_stalwart_dav_user = lib.mkIf cfg.carddavProjection.enable {
          sopsFile = ../../../platforms/nixos/secrets/pim-sync.yaml;
          restartUnits = projectionUnits;
        };

        # The projection unit runs as the operator user (it writes the
        # live journal in $HOME), so the env file is user-owned, unlike
        # the root-owned crm-server-env.
        sops.templates."crm-carddav-dav-env" = lib.mkIf cfg.carddavProjection.enable {
          owner = user;
          inherit group;
          mode = "0400";
          restartUnits = projectionUnits;
          content = lib.generators.toKeyValue { } {
            CRM_CARDDAV_USER = config.sops.placeholder.pim_sync_stalwart_dav_user;
            CRM_CARDDAV_PASSWORD = config.sops.placeholder.crm_stalwart_dav_password;
          };
        };

        # Deliberately NOT chained to the pim-sync timer: pim-sync runs every
        # 5 min when live, so the projection relies on being IDEMPOTENT
        # (journal converge) instead of scheduling; the After= ordering
        # covers the common queue case.
        systemd.services = lib.mkIf cfg.carddavProjection.enable (
          builtins.listToAttrs (
            map (account: {
              name = "crm-carddav-projection-${account}";
              value = {
                description = "Kith CRM — Stalwart → journal people projection (${account}, T13)";
                inherit onFailure;
                after = [ "pim-sync.service" ];
                serviceConfig = lib.mkMerge [
                  {
                    Type = "oneshot";
                    # EnvironmentFile= is a [Service] setting in this nixpkgs
                    # (the unit-level environmentFile option is gone).
                    EnvironmentFile = [ config.sops.templates."crm-carddav-dav-env".path ];
                    User = user;
                    Group = group;
                    # Placeholder refusal (pim-sync config-check pattern): a
                    # PLACEHOLDER value would auth-fail against Stalwart and
                    # bury the cause. Fail loudly, name the paste step.
                    ExecStartPre = [ (lib.getExe projectionConfigCheck) ];
                    ExecStart = [
                      (lib.getExe projectionRun)
                      account
                    ];
                    TimeoutStartSec = "10min";
                  }
                  (serviceOneshotDefaults { })
                ];
              };
            }) cfg.carddavProjection.accounts
          )
        );

        systemd.timers = lib.mkIf cfg.carddavProjection.enable (
          builtins.listToAttrs (
            map (account: {
              name = "crm-carddav-projection-${account}";
              value = {
                description = "Kith CRM Stalwart people projection schedule (${account}, T13)";
                wantedBy = [ "timers.target" ];
                timerConfig = {
                  OnCalendar = cfg.carddavProjection.schedule;
                  RandomizedDelaySec = "5min";
                  Persistent = true;
                };
              };
            }) cfg.carddavProjection.accounts
          )
        );

        assertions = lib.mkIf cfg.carddavProjection.enable [
          {
            assertion = cfg.carddavProjection.accounts != [ ];
            message = "services.crm-server.carddavProjection.accounts: name at least one account, or no unit exists";
          }
        ];
      };
    in
    {
      # T13 (2026-11-13 contacts plan): the Stalwart → Kith people
      # projection (crm `carddav-projection` one-shot), flip-ready
      # DISABLED. Everything below only exists once this is flipped AND
      # the pim-sync books exist (plan graph: T5 → T9 → T13) — enabling
      # it before a real book is on mail.artmann.tech just produces
      # failing one-shots. One unit and one timer PER ACCOUNT
      # (`crm-carddav-projection-<account>`): the crm binary derives the
      # book from the account (pim-sync convention: `Contacts` for the
      # default account, `Contacts (<name>)` for the rest) and keeps its
      # state file beside the journal, so the unit passes neither.
      options.services.crm-server.carddavProjection = {
        enable = lib.mkEnableOption "the Stalwart → Kith people projection timers";

        schedule = lib.mkOption {
          type = lib.types.str;
          default = "hourly";
          description = "systemd OnCalendar for each account's projection run.";
        };

        url = lib.mkOption {
          type = lib.types.str;
          default = "https://mail.artmann.tech";
          description = "Stalwart DAV base URL.";
        };

        accounts = lib.mkOption {
          type = lib.types.listOf (lib.types.strMatching "[a-z][a-z0-9_-]*");
          default = [
            "default"
            "work"
          ];
          description = ''
            Stalwart accounts whose book is projected (the pim-sync token
            stems). Each gets its own unit and timer.
          '';
        };
      };

      imports = [
        inputs.crm.nixosModules.default
        # Platform-truth catalog entry (ADR-008): unconditional — the
        # Kith CRM platform service exists wherever the module set is
        # imported, even where this host has it disabled. Requires
        # nixosModules.catalog (auto-discovered; VM tests must co-import).
        {
          services.catalog.crm = {
            subdomain = "crm";
            port = ports.crm;
            description = "Kith CRM (event-sourced, Pocket ID auth) — the contacts source of truth; Stalwart CardDAV is a planned mirror fed from it";
            healthPath = "/healthz";
          };
        }
        # T13: the Stalwart → journal people projection (its sops values,
        # one unit and one timer per account). A sibling module, so its
        # generated units are their own definitions.
        {
          config = projectionConfig;
        }
      ];

      config = lib.mkIf cfg.enable {
        services.crm-server = {
          package = crmPkg;
          # Operator identity: the LIVE journal lives in the owner's home
          # (adopted in place, 2026-09-18) — a system user cannot reach a
          # 0700 home.
          inherit user group;
          port = ports.crm;
          inherit stateDir;
          environmentFiles = [
            config.sops.templates."crm-server-env".path
          ]
          ++ lib.optionals pocketIdProvisioned [ oidcEnvFile ];
          auth.enable = true;
          oidc = lib.optionalAttrs pocketIdProvisioned {
            issuer = "https://auth.${domain}";
            clientId = crmOidcClientId;
            redirectUrl = "https://crm.${domain}/auth/oauth/pocket-id/callback";
          };
        };

        # The `crm` CLI rides the same package as the server binary; putting
        # the package on the system PATH exposes the owner-facing client
        # (contact-add/note/find) without touching the unit's store-path
        # execution (2026-10-27, crm repo Pareto M21: the CLI shipped but
        # was unreachable from the shell).
        environment.systemPackages = [ crmPkg ];

        # The raw secret is declared UNCONDITIONALLY (outside mkIf): the
        # sops cv-env template in sops.nix references
        # config.sops.placeholder.crm_api_token to activate the CV syncer
        # (CV_CRM_API_KEY), and a placeholder for an undeclared secret
        # fails activation wherever cv.nix lands without this module.
        # The VALUE (encrypted in platforms/nixos/secrets/crm.yaml with
        # the host age PUBLIC key — creatable without root, bank-sync-
        # encryption pattern) is the same token the pre-module era stored
        # at ~/.local/share/crm/api-token; cv.nix derives its base_url
        # from ports.crm.
        sops.secrets.crm_api_token = {
          sopsFile = ../../../platforms/nixos/secrets/crm.yaml;
          restartUnits = [ "crm-server.service" ];
        };

        sops.templates."crm-server-env" = {
          # PID 1 reads EnvironmentFile as root before dropping to the
          # unit user; root ownership matches the cv-env pattern.
          owner = "root";
          group = "root";
          mode = "0400";
          restartUnits = [ "crm-server.service" ];
          content = lib.generators.toKeyValue { } {
            # Guards the machine API (/api + /rest): the CV pipeline sync
            # surface. Read/rotate: sudo sops platforms/nixos/secrets/crm.yaml
            API_TOKEN = config.sops.placeholder.crm_api_token;
          };
        };

        systemd.services = {
          # Fleet layer over the upstream unit: onFailure alerting and
          # the SystemNix-owned harden bound. The fleet bound is
          # DELIBERATELY above the upstream mkDefault "1G": only this
          # deployment knows the LIVE journal size, and the journal's
          # page cache is charged to the unit. 2026-11-29: the 1.54 GB
          # ledger under the 1 GiB cap thrashed for the whole run (13 min
          # to compose the engine, 36.5M reads + 36.1M writes of 4 KB in
          # 35 min = zram swap ping-pong plus re-reads, the QLC root
          # disk pinned at 100% busy). Same binary on a cold copy with a
          # 6G cap: engine composed in 34-50 s, zero memory.high events,
          # zero swap pages, peak 3.2G. 10G is that verified cap plus
          # growth headroom (the ledger grows ~9 MB/day; the throttle
          # line sits at 80% = 8G); crm-alarm-memory-budget alarms once
          # the ledger needs more than that.
          crm-server = {
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              (harden { MemoryMax = lib.mkForce "10G"; })
              (serviceDefaults { })
              # Pairs with the binary's GracefulClose(30s) (crm 26b8ffd+,
              # 2026-11-21): the old unbounded Close overran systemd's 90s
              # default twice and died by SIGKILL mid-stop (the
              # stop-sigterm class). An explicit 45s = 30s bounded drain +
              # 15s margin keeps the kill deliberate, not accidental.
              { TimeoutStopSec = "45s"; }
            ];
          };

          # Bridges the Pocket ID client secret into the env file
          # crm-server consumes (cv-oidc-env pattern). When the secret is
          # missing the unit exits 0 WITHOUT writing the env file; with
          # -passkeys=false that leaves crm-server's -oidc-* family
          # partial, so the server refuses to boot until the provisioner
          # is fixed — no silent no-sign-in degrade.
          crm-oidc-env = lib.mkIf pocketIdProvisioned {
            description = "Kith CRM — Pocket ID OIDC client secret provisioning";
            after = [ "pocket-id-provision.service" ];
            wants = [ "pocket-id-provision.service" ];
            before = [ "crm-server.service" ];
            wantedBy = [ "crm-server.service" ];
            startLimitBurst = 5;
            startLimitIntervalSec = 300;

            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              StateDirectory = "crm-oidc";
              LoadCredential = [
                "pocket-id-secret:${
                  config.services.pocket-id.dataDir or "/var/lib/pocket-id"
                }/client-secrets/${crmOidcClientId}"
              ];
            };

            path = [ pkgs.coreutils ];

            script = ''
              SECRET_FILE="$CREDENTIALS_DIRECTORY/pocket-id-secret"

              if [ ! -s "$SECRET_FILE" ]; then
                echo "crm-oidc-env: Pocket ID secret not found — removing env file so OIDC sign-in stays off"
                rm -f "${oidcEnvFile}"
                exit 0
              fi

              install -d -m 0755 "$(dirname "${oidcEnvFile}")"
              echo "CRM_OIDC_CLIENT_SECRET=$(cat "$SECRET_FILE")" > "${oidcEnvFile}"
              chmod 600 "${oidcEnvFile}"
              echo "crm-oidc-env: Pocket ID client secret written"
            '';
          };

          # Pool leaf creator (cv-backup-dir / miniflux-backup-dir pattern).
          crm-backup-dir = {
            description = "Create Kith CRM backup directory on the HDD pool";
            wantedBy = [ "multi-user.target" ];
            unitConfig.RequiresMountsFor = [ "/mnt/pool" ];
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = "root";
                RemainAfterExit = true;
              }
              # ReadWritePaths targets the MOUNT ROOT (226/NAMESPACE
              # lesson): on a fresh pool the leaf does not exist yet.
              # CAP_CHOWN survives the empty bounding set so the chown
              # below can run (miniflux-backup-dir pattern).
              (harden {
                MemoryMax = "128M";
                ReadWritePaths = [ "/mnt/pool" ];
                CapabilityBoundingSet = "CAP_CHOWN CAP_FOWNER CAP_DAC_OVERRIDE";
              })
              (serviceOneshotDefaults { })
            ];
            script = ''
              mkdir -p ${backupDir}
              chown ${user}:${group} ${backupDir}
              chmod 0755 ${backupDir}
            '';
          };

          # Nightly WAL-safe snapshots of BOTH durable databases (the
          # sqlite backup API — a consistent standalone copy against a
          # RUNNING server; ported from the crm repo's scripts/backup-ledger.sh).
          # The journal is the source of truth: projections are disposable.
          # identity.db (users/passkeys/sessions) joined 2026-10-08 (owner
          # decision "full backups" — its loss previously cost a passkey
          # re-registration). The api-token is deliberately NOT here: it is
          # sops-owned (crm_api_token) and repo-recoverable — no secrets on
          # the pool.
          crm-backup = {
            description = "Kith CRM journal + identity backup (WAL-safe sqlite snapshots)";
            after = [
              "crm-server.service"
              "crm-backup-dir.service"
            ];
            wants = [ "crm-backup-dir.service" ];
            # Order AFTER the pool mount: a detached DAS fails the run as
            # a clean dependency error instead of 226/NAMESPACE.
            unitConfig.RequiresMountsFor = [ backupDir ];
            inherit onFailure;
            startLimitBurst = 5;
            startLimitIntervalSec = 300;
            path = [ pkgs.python3 ];
            # script at unit TOP LEVEL (2026-10-07 fix): serviceConfig is a
            # freeform attrset — nested there, the script serialized
            # line-by-line as garbage [Service] keys (script=/dst=/src=…),
            # the unit rendered without ExecStart, and systemd refused to
            # LOAD it: backups never ran from the 2026-10-03 cutover deploy
            # until this hoist (docs/status/2026-10-07_15-50_* §a5/§d1).
            script = ''
              set -euo pipefail
              python3 - ${stateDir} ${backupDir} <<'PY'
              import datetime, os, sqlite3, sys

              state_dir, backup_dir = sys.argv[1], sys.argv[2]
              stamp = datetime.date.today().isoformat()
              for name in ("ledger", "identity"):
                  src_path = os.path.join(state_dir, name + ".db")
                  if not os.path.exists(src_path):
                      # sqlite would silently CREATE an empty db and mint a
                      # healthy-looking worthless artifact — refuse instead.
                      raise SystemExit(f"crm-backup: {src_path} missing — refusing empty backup")
                  dst_path = os.path.join(backup_dir, f"{name}-{stamp}.db")
                  src = sqlite3.connect(src_path)
                  dst = sqlite3.connect(dst_path)
                  # Stepped copy (pages per internal step, sleep between
                  # steps): the source read lock is held only ~pages at a
                  # time instead of for the whole O(journal bytes) copy.
                  # The one-shot form held the lock ~5 min on 1.45 GB and
                  # wedged a concurrent crm-server boot at engine-open for
                  # 8 min (2026-11-21 08:49, docs/status 13-06 §a6) —
                  # stepped, a restart during backup binds as soon as the
                  # current step yields.
                  src.backup(dst, pages=1024, sleep=0.1)
                  dst.close()
                  src.close()
                  # identity.db carries passkey/session tables (bearer
                  # material) — tighter mode than the journal snapshot.
                  os.chmod(dst_path, 0o600 if name == "identity" else 0o644)
                  print(f"crm-backup: wrote {dst_path}")
              PY
              # 30-day retention (twenty pg_dump pattern): one snapshot
              # per night per database, oldest fall off.
              find ${backupDir} \( -name "ledger-*.db" -o -name "identity-*.db" \) -mtime +30 -delete
            '';
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = user;
                Group = group;
                ReadWritePaths = [ backupDir ];
              }
              (serviceOneshotDefaults { })
              # Legit LONG leg (service-defaults.nix escape hatch): the
              # WAL-safe copy is O(journal bytes). 520 MB took ~4.8 min —
              # under the 5min mkDefault floor and green. At ~1.45 GB
              # (2026-11-21) plus projection-replay contention it crossed
              # the floor and systemd killed the nightly mid-copy, leaving
              # the journal unprotected for the night (ledger-2026-11-21.db
              # partial at 763 MB). 15min = ~3x headroom at ~175 MB/day
              # growth; still bounded for shape-audit class 7.
              { TimeoutStartSec = "15min"; }
              ioTier.background
            ];
          };

          # Alarm set (docs/ops/ALARMS.md in the crm repo is the
          # unit-shaped source of truth for the four journal-reading
          # checks — keep both sides in sync): by-phone storm watch every
          # 10 minutes, journal-growth watch nightly, projection-lag
          # (read-model freshness) watch every 10 minutes, and the
          # SystemNix-owned memory-budget watch every 10 minutes (the
          # ledger versus the fleet harden bound above). The checks are
          # read-only, exit 0 clean / 2 ALARM / 1 operational failure;
          # onFailure relays BOTH alarm and failure (any non-zero rc) to
          # the host's failure unit, and the journal line distinguishes
          # them. The journal-reading scripts run from the working
          # checkout (the blessed path in ALARMS.md); growth keeps its
          # state file under ~/.local/state/crm/ (XDG state convention,
          # lars-owned).
          crm-alarm-byphone = {
            description = "Kith CRM by-phone storm alarm (>=5 5xx or >=20 >2.5s per 10 min)";
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = user;
                Group = group;
                ExecStart = [
                  "/run/current-system/sw/bin/python3 /home/lars/projects/crm/scripts/byphone-health-check.py"
                ];
              }
              (serviceOneshotDefaults { })
            ];
          };

          crm-alarm-journal-growth = {
            description = "Kith CRM journal-growth alarm (>100k events/day or >250 MB/day)";
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = user;
                Group = group;
                ExecStart = [
                  "/run/current-system/sw/bin/python3 /home/lars/projects/crm/scripts/journal-growth-check.py"
                ];
              }
              (serviceOneshotDefaults { })
            ];
          };

          crm-alarm-projection-lag = {
            description = "Kith CRM projection-lag alarm (>50k events behind the journal)";
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = user;
                Group = group;
                ExecStart = [
                  "/run/current-system/sw/bin/python3 /home/lars/projects/crm/scripts/projection-lag-check.py"
                ];
              }
              (serviceOneshotDefaults { })
            ];
          };

          # Memory-budget watch (2026-11-29): the 1 GiB cap under a
          # 1.54 GB journal thrashed crm-server for its whole run (zram
          # swap ping-pong, root disk pinned) while every journal-reading
          # alarm stayed on its own question. This one reads the unit's
          # cgroup: ledger size against memory.high, the memory.high
          # event counter, the cgroup's swap-page RATE per window and its
          # storage traffic per window (state file under
          # ~/.local/state/crm/, the journal-growth alarm's directory).
          # 2026-12-03: the swap check moved from the cumulative
          # pswin+pswpout count to that window rate — the count grows
          # forever here (zram parks the unit's cold pages with no cgroup
          # pressure) and false-fired every 10 min from ~2h after the
          # 2026-12-02 start.
          crm-alarm-memory-budget = {
            description = "Kith CRM memory-budget alarm (ledger must fit the unit's budget; no throttling, no swap ping-pong)";
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = user;
                Group = group;
                ExecStart = [
                  "${pkgs.python3}/bin/python3 ${crmMemoryBudgetCheck} ${stateDir}/ledger.db /home/${user}/.local/state/crm/memory-budget.state"
                ];
              }
              (serviceOneshotDefaults { })
            ];
          };

          # Liveness watchdog (2026-11-18): OnFailure covers crashes only —
          # the 2026-11-17 22:31 CLEAN stop sat unnoticed for 19h while an
          # entire mission queued behind it. The probe asks /healthz (the
          # dumb-on-purpose unauthenticated liveness surface) and alarms
          # on down/slow; script + thresholds live in the crm repo
          # (scripts/liveness-check.py, same contract as the alarm pair).
          crm-liveness = {
            description = "Kith CRM liveness watchdog (/healthz down or slow)";
            inherit onFailure;
            serviceConfig = lib.mkMerge [
              {
                Type = "oneshot";
                User = user;
                Group = group;
                ExecStart = [
                  "/run/current-system/sw/bin/python3 /home/lars/projects/crm/scripts/liveness-check.py"
                ];
              }
              (serviceOneshotDefaults { })
            ];
          };
        };

        systemd.timers.crm-backup = {
          description = "Nightly Kith CRM backup (journal + identity)";
          wantedBy = [ "timers.target" ];
          after = [ "mnt-pool.mount" ];
          timerConfig = {
            # 03:40 — staggered after miniflux (02:45) and cv (03:17),
            # before work hours (the pre-module crm-backup.timer slot).
            OnCalendar = "*-*-* 03:40:00";
            RandomizedDelaySec = "10min";
            Persistent = true;
          };
        };

        systemd.timers.crm-alarm-byphone = {
          description = "Kith CRM by-phone storm alarm schedule (every 10 min)";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "10min";
            OnUnitActiveSec = "10min";
            AccuracySec = "1min";
            Persistent = true;
          };
        };

        systemd.timers.crm-alarm-journal-growth = {
          description = "Kith CRM journal-growth alarm schedule (nightly)";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            # 04:10 — after the backup window, before work hours.
            OnCalendar = "*-*-* 04:10:00";
            RandomizedDelaySec = "10min";
            Persistent = true;
          };
        };

        systemd.timers.crm-alarm-projection-lag = {
          description = "Kith CRM projection-lag alarm schedule (every 10 min)";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "10min";
            OnUnitActiveSec = "10min";
            AccuracySec = "1min";
            Persistent = true;
          };
        };

        systemd.timers.crm-alarm-memory-budget = {
          description = "Kith CRM memory-budget alarm schedule (every 10 min)";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "10min";
            OnUnitActiveSec = "10min";
            AccuracySec = "1min";
            Persistent = true;
          };
        };

        systemd.timers.crm-liveness = {
          description = "Kith CRM liveness watchdog schedule (every 5 min)";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "2min";
            OnUnitActiveSec = "5min";
            AccuracySec = "30s";
            Persistent = true;
          };
        };

        # Service-integration registry entry: ONE declaration fans out to
        # Caddy vHost, Gatus checks, dashboard tile, backup freshness, and
        # system-health monitored-unit metrics. Layer "plain": the Kith
        # carries its OWN auth — Pocket ID OIDC ONLY since 2026-10-17
        # (-passkeys=false upstream; a "protected" Layer 2 gate would
        # double-auth and bypasses LAN clients anyway).
        # The vHost + tile stay dormant while Twenty owns the subdomain
        # (see the cutover note in the module header); the loopback health
        # check + backup + monitoring are live from day one.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          crm-server = {
            subdomain = "crm";
            inherit (cfg) port;
            vHost.layer = if twentyEnabled then "none" else "plain";
            checks = [
              {
                # Functional liveness: /healthz is the server's own probe
                # (unauthenticated by design, main.go) — green means the
                # mux serves.
                name = "Kith CRM";
                group = "Productivity";
                path = "/healthz";
                interval = "5m";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 1000"
                ];
                alert = "Kith CRM down — the event-sourced journal-serving surface is unreachable (unit crm-server). Check: systemctl status crm-server, journalctl -u crm-server";
              }
            ];
            # Tile appears with the vHost claim (cutover): while Twenty
            # lives, its "Twenty CRM" tile owns the crm.<domain> href.
            homepage =
              if twentyEnabled then
                null
              else
                {
                  name = "Kith CRM";
                  group = "Career & CRM";
                  description = "Event-sourced personal CRM (Pocket ID)";
                  icon = "monica.png";
                };
            # Native OIDC (Pocket ID) — the ONLY sign-in method since
            # 2026-10-17: the login page renders the provider button
            # alone, success mints the app session. The secret lands in
            # /var/lib/pocket-id/client-secrets/crm and reaches the server
            # via the crm-oidc-env bridge (above). PKCE S256 enforced.
            oidc = {
              name = "Kith CRM";
              clientId = crmOidcClientId;
              launchURL = "https://crm.${domain}";
              callbackURLs = [ "https://crm.${domain}/auth/oauth/pocket-id/callback" ];
              pkceEnabled = true;
            };
            backup = {
              # Nightly WAL-safe snapshots (crm-backup.timer, 03:40) onto
              # the mirrored pool: ledger-*.db AND identity-*.db. Freshness
              # deliberately anchors on the ledger file only — the journal
              # IS the source of truth; an identity-leg failure fails the
              # whole unit (set -e + onFailure paging), not freshness.
              directory = "/mnt/pool/backups/crm";
              filePattern = "ledger-*.db";
              maxAgeHours = 26;
            };
            monitored = true;
          };
        };

        # ── T13: Stalwart → Kith people projection (flip-ready DISABLED) ──
        #
        # Runs the crm repo's one-shot `-carddav-projection` (read-only IN
        # leg: Stalwart book → journal events, actor carddav-projection,
        # deletions = notes). Scheduling is deliberately NOT chained to the
      };
    };
}
