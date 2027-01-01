lib:
let
  harden = import ./systemd.nix { inherit lib; };
  inherit (import ./systemd/service-defaults.nix lib)
    serviceDefaults
    serviceDefaultsUser
    serviceOneshotDefaults
    serviceOneshotDefaultsUser
    onFailure
    onFailureP0
    ;
in
{
  inherit harden;
  hardenUser = args: harden (args // { mode = "user"; });
  inherit
    serviceDefaults
    serviceDefaultsUser
    serviceOneshotDefaults
    serviceOneshotDefaultsUser
    onFailure
    onFailureP0
    ;
  serviceTypes = import ./types.nix lib;
  # Browser extension ids shared by several consumers (lib/extension-ids.nix).
  extensionIds = import ./extension-ids.nix;

  # Release-verified port handoff for `+`-privileged ExecStartPre use (the
  # berth pattern; see ./port-guard.nix for the full contract). Callers:
  # llama-rag.nix (extracted from its proven portGuardScript 2026-09-18),
  # fastflowlm.nix (:52626 corpse/rogue class, 5 recurrences unguarded).
  mkPortGuard = import ./port-guard.nix lib;

  # Canonical Immich API-key converger (direct api_key INSERT via peer-auth
  # postgres + 0400 key file). Consumers declare keys through
  # `services.immich.apiKeys.<name>` (modules/nixos/services/immich.nix);
  # the discordsync + media-atlas bespoke provisioners predate this helper.
  mkImmichApiKeyProvision = import ./immich-api-key-provision.nix { inherit lib; };

  # A listener a binary binds on EVERY interface (no host switch in the
  # binary) is kept to loopback by the firewall. evo-x2 trusts its LAN
  # interface wholesale, and that accept is appended early in the nixos-fw
  # chain (nixpkgs firewall-iptables.nix: trusted interfaces, then the
  # ports, then extraCommands), so an appended reject is never reached: the
  # reject is INSERTED FIRST, and `! -i lo` lets the reverse proxy through
  # on loopback. For a service that must still reach the internet the
  # kernel's address filter is no alternative (IPAddressDeny=any also denies
  # the unit's own connects). Returns the attributes a module merges into
  # its config; the module asserts networking.firewall.enable itself,
  # because without the firewall nothing renders the rule. Consumers:
  # contract-automation.nix, ksef-sandbox.nix. Pinned by
  # tests/test-contract-automation-vm.nix (a second machine refused on the
  # port, the same wire open to an unfiltered twin).
  loopbackOnlyTcpPort = port: {
    networking.firewall.extraCommands = ''
      ip46tables -w -I nixos-fw 1 -p tcp --dport ${toString port} ! -i lo -j REJECT
    '';
  };

  mkStateDir =
    path: mode: user: group:
    "d ${path} ${mode} ${user} ${group} -";

  # mkPoolDirUnit: the cv-backup-dir pattern (2026-09-04) as a unit generator
  # — the ONLY sanctioned creator of a directory that lives under a removable
  # mount (/mnt/pool). Supersedes the per-module copy of this shape in
  # cv/miniflux/browser-history/geometrikks/signoz/paperless/discordsync.
  #
  # Invariants baked in (do not relax at call sites):
  #   - root oneshot, RemainAfterExit, wantedBy multi-user — mkdir/chown/chmod
  #     are idempotent, so every boot/deploy re-runs safely
  #   - RequiresMountsFor AND ReadWritePaths target the MOUNT ROOT, never the
  #     leaf: on a fresh pool nothing creates the leaf before this unit's
  #     namespace is set up, and a ReadWritePaths entry under the mountpoint
  #     aborts with 226/NAMESPACE before the script can mkdir
  #   - NEVER replace with a tmpfiles rule: pre-mount creation lands on the
  #     root fs and shadows the pool copy (the 9-day DAS shadow-dir incident)
  #   - chown to a service user needs CAP_CHOWN (harden{}'s empty default
  #     bounding set strips it); CAP_FOWNER covers the follow-up chmod on the
  #     then-foreign-owned dir (2026-09-22 EPERM class); CAP_DAC_OVERRIDE
  #     covers traversal. Owner omitted → dir stays root-owned, no caps needed.
  #
  # Returns a full systemd service attrset:
  #   systemd.services.foo-backup-dir = mkPoolDirUnit {
  #     description = "Create Foo backup directory on the HDD pool";
  #     directory = backupDir;
  #     owner = "postgres";   # omit → root-owned (chmod-only)
  #   };
  mkPoolDirUnit =
    {
      description,
      directory,
      owner ? null,
      group ? owner,
      mode ? "0755",
      mountRoot ? "/mnt/pool",
      memoryMax ? "128M",
    }:
    {
      inherit description;
      wantedBy = [ "multi-user.target" ];
      unitConfig.RequiresMountsFor = [ mountRoot ];
      serviceConfig = lib.mkMerge [
        {
          Type = "oneshot";
          User = "root";
          RemainAfterExit = true;
        }
        (harden (
          {
            # MemoryMax, not memoryMax: harden{}'s argument is capitalised and
            # a lowercase key is passed through to the unit verbatim, where
            # systemd rejects it as an unknown directive ("Unknown key
            # 'memoryMax' in section [Service], ignoring") AND the intended
            # ceiling is silently replaced by harden's 512M default
            # (2026-11-02, first booted in the crush-daily VM test).
            MemoryMax = memoryMax;
            ReadWritePaths = [ mountRoot ];
          }
          // lib.optionalAttrs (owner != null) {
            CapabilityBoundingSet = "CAP_CHOWN CAP_FOWNER CAP_DAC_OVERRIDE";
          }
        ))
        (serviceOneshotDefaults { })
      ];
      script = lib.concatStringsSep "\n" (
        [ "mkdir -p ${directory}" ]
        ++ lib.optional (owner != null) "chown ${owner}:${group} ${directory}"
        ++ [ "chmod ${mode} ${directory}" ]
      );
    };

  # mkSqliteBackupUnit: the WAL-safe SQLite backup pair (service + timer) as
  # a unit generator — the contract extracted from browser-history's
  # dbBackup unit and crush-daily's flake module (2026-11-02, plan E1).
  # The canonical script is the SUPERSET of both:
  #   - clean skip when the database does not exist yet
  #   - crash-remnant healing: a run killed mid-.backup leaves a
  #     <prefix>*.sqlite-journal remnant whose sqlite "recovery" silently
  #     ROLLS BACK later copies of the sibling — drop BOTH loudly
  #   - online `.backup` via -readonly (a read-write root open of the live
  #     WAL database can create root-owned -shm/-wal sidecars)
  #   - quick_check on the TEMP copy, atomic rename only after it passes:
  #     a killed run can never leave a torn file that looks valid
  #   - the quick_check opens the closed copy IMMUTABLY: the artifact's
  #     header still says WAL after .backup, so a plain read-only open of
  #     it creates <tmp>-wal/-shm sidecars that outlive the rename (two
  #     orphans per database per run piled up on the pool until 2026-12-10)
  #   - age-based retention matching prefix + tmp + journal remnants
  #
  # Returns { services.<name>; timers.<name>; } for a caller-side
  # `systemd = mkSqliteBackupUnit { ... };` (module-system merge handles the
  # pair alongside sibling keys).
  #
  # Invariants baked in (do not relax at call sites):
  #   - RequiresMountsFor targets the backup directory: a detached DAS fails
  #     the run as a clean dependency error, never 226/NAMESPACE
  #   - ReadWritePaths is exactly the backup directory
  #   - the timer is Persistent (missed runs while powered off catch up)
  #
  # mkPoolDirUnit wiring for the directory itself stays at the call site
  # (pool-leaf creation is host-shaped, cv-backup-dir pattern).
  mkSqliteBackupUnit =
    {
      pkgs,
      name,
      description,
      dbPath,
      backupDir,
      prefix,
      retentionDays,
      startAt,
      timestampFormat ? "%Y-%m-%d",
      serviceDeps ? [ ],
      timerAfter ? [ ],
      onFailureDeps ? [ ],
      startLimitBurst ? 5,
      startLimitIntervalSec ? 300,
      memoryMax ? "512M",
      # CapabilityBoundingSet for the single harden call — pass
      # "CAP_DAC_READ_SEARCH" when the DB sits behind a 0700 DynamicUser
      # StateDirectory. A SEPARATE harden{} in extraServiceConfig would
      # conflict on CapabilityBoundingSet (two plain strings cannot merge).
      caps ? "",
      extraServiceConfig ? [ ],
    }:
    {
      services.${name} = {
        inherit description;
        after = serviceDeps;
        wants = serviceDeps;
        unitConfig.RequiresMountsFor = [ backupDir ];
        onFailure = onFailureDeps;
        inherit startLimitBurst;
        inherit startLimitIntervalSec;
        serviceConfig = lib.mkMerge (
          [
            {
              Type = "oneshot";
              ExecStart = pkgs.writeShellScript name ''
                set -euo pipefail
                db="${dbPath}"
                if [ ! -f "$db" ]; then
                  echo "${name}: database $db does not exist yet — nothing to back up"
                  exit 0
                fi
                find ${backupDir} -name "${prefix}*.sqlite-journal" | while read -r j; do
                  echo "${name}: healing crash-interrupted backup remnant: $j (+ sibling)"
                  rm -f "$j" "''${j%-journal}"
                done
                timestamp=$(date +${timestampFormat})
                dst="${backupDir}/${prefix}$timestamp.sqlite"
                # mktemp'd sibling (audit class A: a fixed .tmp name collides
                # with stale leftovers and cannot self-heal) — the trap plus
                # the ${prefix}*.sqlite* retention match keep any crash
                # remnant from lingering.
                tmp="$(mktemp "$dst.XXXXXX")"
                trap 'rm -f "$tmp"' EXIT
                ${lib.getExe pkgs.sqlite} -readonly "$db" ".backup '$tmp'"
                # immutable=1, not -readonly: the artifact's header still says
                # WAL, and a read-only open of it creates <tmp>-wal/-shm
                # sidecars that outlive the rename below. The immutable open
                # touches nothing on disk and still fails on a torn copy.
                ${lib.getExe pkgs.sqlite} "file:$tmp?immutable=1" "PRAGMA quick_check;" | grep -qx ok
                mv "$tmp" "$dst"
                echo "${name}: wrote $dst"
                find ${backupDir} -name "${prefix}*.sqlite*" -mtime +${toString retentionDays} -delete
              '';
              ReadWritePaths = [ backupDir ];
            }
            (harden (
              {
                MemoryMax = memoryMax;
              }
              // lib.optionalAttrs (caps != "") {
                CapabilityBoundingSet = caps;
              }
            ))
            (serviceOneshotDefaults { })
          ]
          ++ extraServiceConfig
        );
      };
      timers.${name} = {
        description = "${description} (timer)";
        wantedBy = [ "timers.target" ];
        after = timerAfter;
        timerConfig = {
          Persistent = true;
        }
        // startAt;
      };
    };

  # mkMetricTextfileCollector: the fail-closed Prometheus textfile collector
  # pair (service + timer) as a unit generator (plan E2, extracted from
  # browser-history's agent-metrics unit 2026-11-02). The wrapper owns the
  # ATOMICITY contract; the caller's script owns the METRICS:
  #   - caller script emits Prometheus lines on stdout (HELP/TYPE/values)
  #   - stdout lands in a mktemp sibling, chmod 644, atomic mv — node
  #     exporter never scrapes a half-written file, and the sticky 1777
  #     textfile dir's rename-over-foreign-owned rejection is handled by
  #     running as root with CAP_FOWNER when needed (caller's caps)
  #   - a non-zero body exit leaves the PREVIOUS file in place (no mv): the
  #     collector never publishes a torn or empty metric set
  #   - OMIT-ON-ERROR RULE (caller-side, load-bearing): when a source is
  #     unreadable, emit ONLY the scrape_errors gauge and still exit 0 —
  #     an omitted "active/up" metric fails the alert, a frozen green one
  #     phantom-greens it
  # Returns { services.<name>; timers.<name>; } for a caller-side
  # `systemd = mkMetricTextfileCollector { ... };`.
  mkMetricTextfileCollector =
    {
      pkgs,
      name,
      description,
      outFile,
      script,
      timerConfig,
      textfileDir ? dirOf outFile,
      timeoutStartSec ? "3min",
      memoryMax ? "128M",
      caps ? "",
      extraPath ? [ ],
      onFailureDeps ? [ ],
      startLimitBurst ? 5,
      startLimitIntervalSec ? 300,
    }:
    {
      services.${name} = {
        inherit description;
        inherit startLimitBurst;
        inherit startLimitIntervalSec;
        onFailure = onFailureDeps;
        path = [ pkgs.coreutils ] ++ extraPath;
        serviceConfig = lib.mkMerge [
          {
            Type = "oneshot";
            User = "root";
            TimeoutStartSec = timeoutStartSec;
          }
          (harden (
            {
              ReadWritePaths = [ textfileDir ];
              MemoryMax = memoryMax;
            }
            // lib.optionalAttrs (caps != "") {
              CapabilityBoundingSet = caps;
            }
          ))
          (serviceOneshotDefaults { })
        ];
        script = ''
          set -eu
          OUT="${outFile}"
          mkdir -p "${textfileDir}"
          TMP="$(mktemp "$OUT.XXXXXX")"
          chmod 644 "$TMP"
          trap 'rm -f "$TMP"' EXIT
          (
          ${script}
          ) > "$TMP"
          mv "$TMP" "$OUT"
        '';
      };
      timers.${name} = {
        description = "${description} (timer)";
        wantedBy = [ "timers.target" ];
        inherit timerConfig;
      };
    };

  # unitExecText: a unit's Exec* line texts + Environment entries as one
  # concatenated string — the shared scan surface of the port-registry and
  # gatus-coverage eval audits (identical scanner, zero drift: a new Exec
  # key or Environment form added here lands in BOTH audits at once).
  # " \n " separator keeps line-position info for error messages.
  unitExecText =
    svc:
    let
      scanKeys = [
        "ExecStart"
        "ExecStartPre"
        "ExecStartPost"
        "ExecStop"
        "ExecStopPost"
        "ExecReload"
        "ExecCondition"
      ];
      envToString =
        env:
        if builtins.isAttrs env then
          lib.mapAttrsToList (k: v: "${k}=${toString v}") env
        else
          map toString (lib.toList env);
    in
    lib.concatStringsSep " \n " (
      (map (
        k:
        if svc.serviceConfig ? ${k} then
          (lib.concatMapStringsSep " " toString (lib.toList svc.serviceConfig.${k}))
        else
          ""
      ) scanKeys)
      ++ (lib.optionals (svc.serviceConfig ? Environment) (envToString svc.serviceConfig.Environment))
    );

  # extractPortLiterals: port numbers from unit Exec/Environment text in the
  # three forms this repo actually writes them:
  #   host-form   127.0.0.1:8099 / localhost 25 / 0.0.0.0:53
  #   colon-form  <non-alnum>:<digits>   (listen=:8100, http://host:8080/x)
  #   flag-form   --port 8100 / --port=8100
  # Trailing boundary excludes letters so model-tag lookalikes
  # ("qwen3.6-moe:35b-a3b" — live false positive on first deploy of the
  # port-registry guard) never match; "--port=8100abc" is not a port literal.
  # KNOWN LIMITATION: word:NNN tokens ("DELAY:300") are lexically
  # indistinguishable from host:port ("resend.com:587" — letters before the
  # colon are legitimate hostnames) and DO extract when NNN is in the 2-65535
  # range; per-audit allowPorts is the sanctioned escape.
  # Zero-padded groups ("10:00" timestamps → "00") are DROPPED before
  # toInt: a leading zero is never a port literal in this repo's style,
  # and lib.toInt("00") dies on the octal/decimal ambiguity (2026-11-08,
  # first hit when the scanner met scripts/ prose — same fix for both
  # consuming audits).
  extractPortLiterals =
    text:
    let
      portRegex = "((127\\.0\\.0\\.1|localhost|0\\.0\\.0\\.0)[: ]([0-9]{2,5})([^0-9]|$))|([^0-9]:([0-9]{2,5})([^0-9a-zA-Z]|$))|(--port[ =]([0-9]{2,5})([^0-9a-zA-Z]|$))";
      parts = builtins.split portRegex text;
      digitGroups = builtins.filter (g: builtins.isString g && builtins.match "[0-9]+" g != null) (
        lib.flatten (map (x: if builtins.isList x then x else [ ]) parts)
      );
      portCandidates = builtins.filter (g: builtins.match "0[0-9]+" g == null) digitGroups;
    in
    lib.unique (builtins.filter (p: p >= 2 && p <= 65535) (map lib.toInt portCandidates));

  mkSecretCheck =
    pkgs:
    {
      name,
      secretPath,
      message,
      extraCheck ? "",
    }:
    pkgs.writeShellApplication {
      name = "check-${name}";
      runtimeInputs = [ pkgs.coreutils ];
      text = ''
        secret_path="${secretPath}"
        if [ ! -s "$secret_path" ]; then
          echo "${message}" >&2
          exit 1
        fi
        ${extraCheck}
      '';
    };

  mkDesktopNotifyService =
    pkgs:
    {
      name,
      description,
      checkScript,
      runtimeInputs,
      user,
      uid,
      interval ? "5min",
      bootDelay ? "2min",
      hardenFn ? harden,
      extraHarden ? { },
      extraServiceConfig ? { },
    }:
    let
      script = pkgs.writeShellApplication {
        name = "${name}-check";
        inherit runtimeInputs;
        text = checkScript;
      };
    in
    {
      timer = {
        description = "Periodic ${description}";
        timerConfig = {
          OnBootSec = bootDelay;
          OnUnitActiveSec = interval;
          Persistent = true;
        };
        wantedBy = [ "timers.target" ];
      };

      service = {
        inherit description onFailure;
        serviceConfig = lib.mkMerge [
          {
            Type = "oneshot";
            User = user;
            Environment = [
              "DISPLAY=:0"
              "WAYLAND_DISPLAY=wayland-1"
              "XDG_RUNTIME_DIR=/run/user/${uid}"
            ];
            ExecStart = lib.getExe script;
            StandardOutput = "journal";
            StandardError = "journal";
          }
          # NOTE (bug found by the nixos-modules collection's tests/lib-eval.nix,
          # 2026-11-13): this call was `hardenFn (lib.mkMerge [base extraHarden])`
          # — a merge-WRAPPER as call arguments. Named-arg binding never saw
          # ProtectHome/NoNewPrivileges (params fell back to their defaults —
          # the exact OPPOSITE of the intended neutralization), the result
          # carried `_type`/`contents` garbage, and the option merge unwrapping
          # it silently DISCARDED every harden default. Plain attrset union is
          # the correct input-merge shape; identical fix applied in the
          # collection's lib/default.nix.
          (hardenFn (
            {
              ProtectHome = false;
              NoNewPrivileges = false;
            }
            // extraHarden
          ))
          extraServiceConfig
        ];
      };
    };

  mkHttpCheck =
    {
      name,
      group,
      url,
      interval ? "30s",
      conditions ? [ "[STATUS] == 200" ],
      alerts ? [ ],
      client ? { },
      headers ? { },
      method ? null,
      body ? null,
    }:
    {
      inherit
        name
        group
        url
        interval
        conditions
        alerts
        ;
    }
    // lib.optionalAttrs (client != { }) { inherit client; }
    // lib.optionalAttrs (headers != { }) { inherit headers; }
    // lib.optionalAttrs (method != null) { inherit method; }
    // lib.optionalAttrs (body != null) { inherit body; };

  # Discord alert for a gatus endpoint. NOTE: the YAML field is
  # `description` (gatus alert.Alert yaml tag) — `desc:` is silently
  # dropped by yaml.v3 and never reaches Discord.
  discordAlert = desc: [
    {
      type = "discord";
      description = desc;
    }
  ];

  ports =
    let
      raw = (import ./ports.nix).ports;
      byValue = builtins.groupBy (name: toString raw.${name}) (builtins.attrNames raw);
      dupes = builtins.filter (v: builtins.length byValue.${v} > 1) (builtins.attrNames byValue);
      dupeMsg = builtins.concatStringsSep "; " (
        map (v: "port ${v} used by: ${builtins.concatStringsSep ", " byValue.${v}}") dupes
      );
    in
    if dupes == [ ] then raw else builtins.throw "Port collision: ${dupeMsg}";

  # BFQ I/O priority tiers for the evo-x2 QLC NVMe. Each helper returns a
  # systemd serviceConfig fragment — merge with `mkMerge` alongside `harden {}`.
  #
  # Tier philosophy: lower BE priority = higher I/O precedence. SSH (BE/1) always
  # gets I/O before builds (BE/7). Maintenance (idle) only runs when nothing else
  # needs I/O. This prevents build storms from freezing SSH sessions.
  #
  # Usage: `serviceConfig = lib.mkMerge [ (harden {}) (ioTier.build) ];`
  ioTier = {
    # BE/1 — SSH and critical remote access. Highest priority below realtime.
    interactive = {
      IOSchedulingClass = "best-effort";
      IOSchedulingPriority = 1;
    };
    # BE/3 — Desktop session (compositor, shell, audio). Must stay responsive.
    desktop = {
      IOSchedulingClass = "best-effort";
      IOSchedulingPriority = 3;
    };
    # BE/4 — Default for unclassified services. Most services sit here implicitly.
    service = {
      IOSchedulingClass = "best-effort";
      IOSchedulingPriority = 4;
    };
    # BE/5 — Latency-sensitive databases needing consistent I/O without
    # starving interactive/desktop workloads (clickhouse, monitor365).
    heavyDB = {
      IOSchedulingClass = "best-effort";
      IOSchedulingPriority = 5;
    };
    # BE/6 — Standard background daemons tolerating I/O latency
    # (signoz, discordsync, browser-history).
    background = {
      IOSchedulingClass = "best-effort";
      IOSchedulingPriority = 6;
    };
    # BE/7 — Batch builds and CI. Lowest BE priority + CPU Nice=10.
    # Nix builds, automated commits, git runners.
    build = {
      IOSchedulingClass = "best-effort";
      IOSchedulingPriority = 7;
      Nice = 10;
    };
    # idle — Maintenance tasks using I/O only when nothing else needs it.
    # BFQ serves these last. Pairs with CPU Nice=10 (fstrim, clamav).
    maintenance = {
      IOSchedulingClass = "idle";
      Nice = 10;
    };
  };

  rocm = import ./rocm.nix;

  # The multimodal projector of a llama.cpp model (llama-server --mmproj):
  # the one option and the one resolver for every module that starts the
  # server (llama-chat, llama-vlm, kaby). Owner directive 2026-12-21: a
  # model with a projector beside it is always mounted with it.
  llamaMmproj = import ./llama-mmproj.nix lib;

  mkFilesystem = import ./filesystems.nix lib;

  # wrapWithMemoryLimit: creates a wrapper script that runs a command under a
  # systemd transient user scope with cgroup MemoryMax + I/O scheduling limits.
  # Prevents memory-hungry dev/test commands (cargo test, go test, pnpm) from
  # consuming all system RAM on memory-constrained hosts like evo-x2 (Strix Halo
  # with chronic GPUActive memory pressure), AND prevents their I/O from starving
  # the desktop on QLC NAND (BE/7 yields to desktop BE/3 — fixes Helium 3 FPS
  # video drops during build storms).
  #
  # I/O defaults match ioTier.build: best-effort priority 7 + Nice=10. This is
  # deliberate — NOT idle class, which would stall foreground builds whenever
  # any background I/O runs. BE/7 gives builds the lowest best-effort priority
  # while still making forward progress.
  #
  # Returns a writeShellApplication derivation. NOT for use inside Nix build
  # sandboxes (systemd-run is unavailable there). Use in devShells or
  # system/user packages.
  #
  # Example:
  #   wrapWithMemoryLimit pkgs {
  #     name = "go-test";
  #     maxMemory = "4G";
  #     command = lib.getExe pkgs.go;
  #     extraArgs = ["test"];
  #   }
  #   → produces a `go-test-memlimit` script that runs `go test "$@"` under
  #     MemoryMax=4G, IOSchedulingClass=best-effort/7, Nice=10
  wrapWithMemoryLimit =
    pkgs:
    {
      name,
      maxMemory,
      command,
      extraArgs ? [ ],
      ioClass ? "best-effort",
      ioPriority ? 7,
      nice ? 10,
    }:
    pkgs.writeShellApplication {
      name = "${name}-memlimit";
      runtimeInputs = [ pkgs.systemd ];
      text = ''
        exec systemd-run \
          --user --collect --wait \
          --same-dir \
          --setenv="*" \
          -p MemoryMax=${maxMemory} \
          -p IOSchedulingClass=${ioClass} \
          -p IOSchedulingPriority=${toString ioPriority} \
          -p Nice=${toString nice} \
          -- ${command} ${lib.escapeShellArgs extraArgs} "$@"
      '';
    };

  # mkOidcGate: generates a systemd config fragment that gates service startup
  # on OIDC stack readiness (Pocket ID + DNS resolution + TLS).
  #
  # The generated ExecStartPre probes the OIDC discovery endpoint via curl,
  # verifying the full chain: DNS resolution → TLS handshake → HTTP 200.
  # This is more robust than pure After= ordering because dnsblockd is
  # Type=simple (process started ≠ DNS resolving) and Pocket ID's own
  # ExecStartPost healthz only checks localhost (no DNS/TLS).
  #
  # Returns: { after, wants, serviceConfig.ExecStartPre }
  # Merge with: systemd.services.foo = lib.mkMerge [ (mkOidcGate {...}) {...} ];
  #
  # Gate budget is 300s (150 retries × 2s): dnsblockd needs ~2min at boot to
  # load its 3.9M-entry blocklist mapping before it answers *.home.lan DNS
  # (measured 2026-08-31: DNS ready at 16:39:58 while the old 120s budget
  # expired at 16:40:01 — oauth2-proxy + gatus + browser-history failed into
  # OnFailure Discord alerts on every slow boot, then self-healed 5s later).
  # The fragment sets TimeoutStartSec = mkDefault "6min" so consumers that
  # merge the whole serviceConfig get a matching ceiling automatically;
  # consumers that pick only ExecStartPre must set their own — enforced at
  # eval time by gate-timeout-audit.nix (≥ 6min for oidc gates).
  #
  # Example:
  #   mkOidcGate { inherit pkgs domain; serviceName = "gatus"; }
  #   → { after = ["network-online.target" "pocket-id.service" ...];
  #       wants = [...]; serviceConfig.ExecStartPre = ["+gatus-wait-oidc"]; }
  mkOidcGate =
    {
      pkgs,
      domain,
      serviceName,
      includeProvision ? true,
    }:
    let
      deps = [
        "network-online.target"
        "pocket-id.service"
        "dnsblockd.service"
      ]
      ++ lib.optional includeProvision "pocket-id-provision.service";
      script = pkgs.writeShellApplication {
        name = "${serviceName}-wait-oidc";
        runtimeInputs = [ pkgs.curl ];
        text = ''
          echo "${serviceName}: waiting for OIDC endpoint at auth.${domain}..."
          curl -sf --max-time 5 --retry 150 --retry-delay 2 --retry-all-errors \
            -o /dev/null "https://auth.${domain}/.well-known/openid-configuration" \
            || {
              echo "${serviceName}: OIDC endpoint unreachable after 300s" >&2
              exit 1
            }
          echo "${serviceName}: OIDC endpoint ready (TLS verified)"
        '';
      };
    in
    {
      # Consumers pull in via wantedBy = [ "late-applications.target" ]
      # (modules/nixos/services/late-applications.nix): readiness waits stay
      # off the boot critical chain WITHOUT arming an ordering cycle. The
      # pre-2026-10-26 shape (after = multi-user.target here) armed the
      # cycle class that deleted gitea-runner/geometrikks/crowdsec start
      # jobs — after=multi-user must never appear on a gate or gate
      # consumer again (enforced by ordering-cycle-audit.nix).
      after = deps;
      wants = deps;
      serviceConfig = {
        ExecStartPre = [ "+${lib.getExe script}" ];
        TimeoutStartSec = lib.mkDefault "6min";
      };
    };

  # mkDnsGate: generates a systemd config fragment that gates service startup
  # on DNS resolution readiness. Probes via getent (no TLS, no HTTP).
  #
  # Use for services that need DNS resolution at init time but don't depend
  # on the OIDC stack (e.g., searxng engine init, forgejo OIDC DNS resolution).
  #
  # Returns: { after, wants, serviceConfig }
  #
  # Default budget is 180s (90 attempts × 2s), raised from 120s on 2026-08-31:
  # dnsblockd needs ~2min at boot to load its blocklist mapping (same measured
  # boot that broke the OIDC gate's old 120s budget), so a 120s DNS gate is
  # marginally expired on every slow boot. The fragment sets
  # TimeoutStartSec = mkDefault "4min" (budget + margin); gate-timeout-audit.nix
  # enforces ≥ 4min on every consumer (≥ 6min for -wait-oidc units).
  #
  # Example:
  #   mkDnsGate { inherit pkgs serviceName; hostname = "wikidata.org"; fatal = false; }
  mkDnsGate =
    {
      pkgs,
      serviceName,
      hostname,
      maxAttempts ? 90,
      intervalSec ? 2,
      fatal ? true,
    }:
    let
      script = pkgs.writeShellApplication {
        name = "${serviceName}-wait-dns";
        runtimeInputs = [ pkgs.getent ];
        text = ''
          echo "${serviceName}: waiting for DNS resolution of ${hostname}..."
          for _ in $(seq 1 ${toString maxAttempts}); do
            if getent hosts ${hostname} >/dev/null 2>&1; then
              echo "${serviceName}: DNS resolution ready"
              exit 0
            fi
            sleep ${toString intervalSec}
          done
          echo "${serviceName}: DNS not ready after ${toString (maxAttempts * intervalSec)}s" >&2
          ${if fatal then "exit 1" else "exit 0"}
        '';
      };
    in
    {
      # Same consumer contract as mkOidcGate above: wantedBy
      # late-applications.target, never after=multi-user.target (the
      # 2026-10-26 ordering-cycle class — see late-applications.nix).
      after = [
        "network-online.target"
        "dnsblockd.service"
      ];
      wants = [
        "network-online.target"
        "dnsblockd.service"
      ];
      serviceConfig = {
        ExecStartPre = [ "+${lib.getExe script}" ];
        TimeoutStartSec = lib.mkDefault "4min";
      };
    };
}
