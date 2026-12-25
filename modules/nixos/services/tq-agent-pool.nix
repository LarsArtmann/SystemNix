# Runbook: docs/services/tq.md
# tq agent-pool — SystemNix deployment overlay for go-taskqueue
#
# Upstream module (inputs.go-taskqueue.nixosModules.default, imported in
# systems/evo-x2.nix next to bank-sync) declares services.tq-agent-pool
# options + the two systemd units (pool + read-only dashboard). SystemNix
# adds the house wiring:
#
#   - Runs as the PRIMARY USER (lars): headless crush agents write and
#     commit inside ~/projects and need that user's git identity, ssh
#     credentials and crush config (crushrc + sops-rendered provider keys)
#   - SQLite journal on the mirrored HDD pool (/mnt/pool/services/tq,
#     btrbk-pool snapshotted subvolume) — bank-sync/atticd placement class
#   - Dashboard (tq serve) binds 127.0.0.1:<ports.tq>; Caddy vHost
#     tq.<domain> (protectedVHost: LAN bypass + external forward-auth) is
#     the sole external entry point — the dashboard renders task payloads
#     and error tails, hence SSO, never Layer 0
#   - tq-bootstrap oneshot seeds the dogfood rails per repo (.tq-verify +
#     .crushrc autonomy block, model pins where the template can express them —
#     glm-5.3-flash @ xhigh for CV/go-taskqueue — on crush v0.102.0 that
#     model ships in the catalog with reasoning levels, so the block-written
#     line sends thinking ENABLED at effort max whatever effort it names;
#     SystemNix's glm-5.4 @ max line lives in its repo-owned .crushrc so it
#     can carry `--think` — committed locally, never pushed) — idempotent,
#     runs at deploy
#   - Dead letters + budget exhaustion alert via the PapDashboard bridge
#     (TQ_PAP_API_KEY from the shared papdashboard sops key, dedicated
#     root-owned template so arbitrary agent payloads never see other
#     services' secrets)
#   - Pool knobs calibrated from the live round-9 dogfood window
#     (concurrency 2, budget 30/day, max-per-tick 3, review on)
#
# NO house harden{} on the pool unit — deliberate: upstream pins
# ProtectSystem=full and NO ProtectHome restriction because agents must
# write/commit inside $HOME repos; harden{}'s ProtectHome=read-only +
# ProtectSystem=strict would break every agent task at first write.
_: {
  flake.nixosModules.tq-agent-pool =
    {
      config,
      options,
      lib,
      pkgs,
      inputs,
      ...
    }:
    let
      cfg = config.services.tq-agent-pool;
      primaryUser = config.users.primaryUser or "lars";
      domain = config.networking.domain;
      # Same git-in-sandbox override as the `tq` entry in
      # lib/lars-packages.nix: the upstream checkPhase test suite shells
      # out to git (TestDoctorTreeGofmt, 2026-10-02) and the go-standard
      # sandbox ships none. Drop both when upstream's flake adds git to
      # nativeBuildInputs. vendorHash shim DROPPED 2026-10-07 (class comment
      # at lib/lars-packages.nix): upstream's own flake carries the hash.
      # vendorHash shim RE-ADDED 2026-10-27 lock float (same re-stale class
      # as the lars-packages `tq` surface): go-taskqueue@420d171 baked
      # 2zqvcUaJ re-staled, got 7YE9PJMW (first-hand keep-going proof,
      # ~/.cache/lockfloat/float-proof-20261027-172949.log). Drop when
      # upstream bakes 7YE9PJMW.
      # RE-STALE 2026-10-28 blanket float: go-taskqueue@a0ed057 needs
      # go-health v0.8.1, which the 7YE9PJMW module cache lacks (the stale
      # FOD was reused because a fixed-output path is keyed by the SPECIFIED
      # hash); fresh fakeHash probe got 4zISVNEX. Same value as the
      # lars-packages `tq` surface — update BOTH together.
      # doCheck gated off 2026-10-05: upstream's TestAgentsDocSizeGuard is red at
      # the locked rev (AGENTS.md 17102 B > the repo's own 15400 B budget);
      # drop the gate when upstream prunes/resets and the lock moves past.
      tqPkg =
        inputs.go-taskqueue.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs
          (old: {
            nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.git ];
            doCheck = false;
            # RE-STALE 2026-11-02 04:12 lock float: at go-taskqueue@0e1679dd
            # spec 4zISVNEX, got wtkejgEG (first-hand,
            # ~/.cache/lockfloat/float-proof-20261102-043225-lars.log). Same
            # value as the lars-packages `tq` surface — update BOTH together.
            # RE-STALE 2026-11-10 nixpkgs-pin revert wave: at go-taskqueue@1f6932f2
            # spec WI3MDA8Xl, got +JIm293yLj (first-hand keep-going,
            # ~/.cache/toplevel-build-20261110-f.log). Same value as the
            # lars-packages `tq` surface (already updated there) — update BOTH
            # together. Drop when upstream bakes +JIm293yLj.
            # RE-STALE 2026-11-27 10:34 daemon lock float (97b74f040): at
            # go-taskqueue@af5b6ec5 spec +JIm293yLj, got HqHkPDVQ (first-hand
            # check-mode rebuild, pre-deploy §11 cached-FOD audit — the stale
            # FOD was silently REUSED in cache, the 2026-10-28 trap). Same
            # value as the lars-packages `tq` surface — update BOTH together.
            # Drop when upstream bakes HqHkPDVQ.
            # RE-STALE 2026-11-28 03:33 daemon lock float (ec99c8956): at
            # go-taskqueue@c9f67c88 (0.4.2) spec HqHkPDVQ, got fneDiCvx
            # (first-hand check-mode rebuild, pre-deploy §11 cached-FOD audit —
            # REUSED in cache again). NOT drop-safe: got ≠ the upstream bake at
            # c9f67c88 (flake.nix:78). Same value as the lars-packages `tq`
            # surface — BOTH moved in the same pass. Drop when upstream bakes
            # fneDiCvx.
            # RE-STALE AGAIN 2026-12-12 06:13 (lock rev 17682feb9b09): spec
            # fneDiCvx, got TbqKOJ57 (check-mode rebuild of the go-modules
            # FOD; plain --realise returned 0 because the fneDiCvx path is
            # still valid — the REUSED-FOD trap). The drv path moved off
            # 2blfxy91 while the got did not, i.e. only the source moved.
            vendorHash = "sha256-TbqKOJ57ZVdEZpyrHY96keDmGFzSZDC3+uEaPriouo8=";
          });
      inherit (import ../../../lib/default.nix lib)
        harden
        serviceDefaults
        serviceOneshotDefaults
        onFailure
        ports
        ioTier
        mkStateDir
        ;

      textfileDir = "/var/lib/prometheus-node-exporter/textfile_collectors";

      # The pure-eval wiring test declares no user: 1000 is the host's value.
      poolUid = config.users.users.${primaryUser}.uid or 1000;

      # The verify gate in a scope of its own (2026-12-21). The pool bounds
      # itself (MemoryMax below), and every task exit ran the repository's
      # gate inside that cgroup: the evaluation outgrew the pool and the
      # kernel ended the pool with it, agents included. go-taskqueue from
      # 2efea547 starts each gate, and the baseline probe that re-runs a
      # failed one, through this line, so `sh -c <verify>` runs under the
      # user manager with a ceiling and a runtime of its own and keeps the
      # caller's environment, streams and exit status. `{task}` is the task
      # id (`<id>-baseline` for the probe), so every gate has its own name.
      # The scope ends with the user manager: a switch that restarts it
      # fails a gate in flight (the task keeps its attempt: gate-dead).
      tqVerifyWrapper = "${lib.getExe' pkgs.systemd "systemd-run"} --user --scope --quiet --collect --unit=tq-verify-{task} -p MemoryMax=32G -p MemorySwapMax=0 -p RuntimeMaxSec=45min --";

      # Freeze-25 IO discipline (2026-10-14 task queue): the pool's 3 yolo
      # agents read ~864 GB across five zone-6 trip windows in one morning
      # (guard io.stat: +191/+128/+90/+272/+183 GB). Two legs:
      #   1. PSI entry gate — refuse the unit start while io-PSI some avg10
      #      >= 30% (the same band the migrate-_ entry gates use): starting
      #      a harvest/agent battery into a storm is the crash-loop
      #      amplifier class (freezes #20-#22, six post-crash re-fires).
      #      2026-10-17 (M10): the inline tq-pool-psi-gate script was folded
      #      into the SHARED pkgs.maintenance-entry-gate (dedup; same PSI
      #      band, trip-window deliberately 0: on 2026-10-17 because the
      #      60-min guard trip window would have needed the startLimitBurst
      #      re-sized for the longer refusal tail; the ExecCondition skip of
      #      2026-12-19 removed that cost, the window is a policy choice).
      #   2. tq-pool-io-metrics (below) — cumulative cgroup read/write
      #      accounting + per-device io.stat + live agent count + newest
      #      task log, so the next "~864 GB" morning answers WHICH agent
      #      on WHICH disk in ONE Prom query.

      tqPoolIoMetrics = pkgs.writeShellApplication {
        name = "tq-pool-io-metrics";
        runtimeInputs = [
          pkgs.systemd
          pkgs.coreutils
          pkgs.gawk
          pkgs.findutils
          pkgs.gnugrep
        ];
        text = ''
          OUT="${textfileDir}/tq_agent_pool_io.prom"
          # Unique tmp per run (mktemp): the sticky 1777 textfile dir holds
          # stale foreign-owned leftovers (mail-relay 2026-09-02 class).
          mkdir -p "${textfileDir}"
          TMP="$(mktemp "${textfileDir}/tq_agent_pool_io.prom.XXXXXX")"
          chmod 644 "$TMP"
          trap 'rm -f "$TMP"' EXIT

          values=$(systemctl show tq-agent-pool.service -p IOReadBytes -p IOWriteBytes --value 2>/dev/null) || true
          # systemctl --value prints "[not set]" (or empty) when IOAccounting
          # is off or the unit has no cgroup yet — unguarded writes poison
          # the textfile and node_exporter rejects the whole file
          # (system-health nrestarts="[not" incident, 2026-09-20).
          read_bytes=$(printf '%s\n' "$values" | head -n 1)
          write_bytes=$(printf '%s\n' "$values" | tail -n 1)
          case "$read_bytes" in '''|*[!0-9]*) read_bytes=0 ;; esac
          case "$write_bytes" in '''|*[!0-9]*) write_bytes=0 ;; esac

          # Live agent count: crush processes inside the pool cgroup only
          # (never the whole user session tree — the owner's interactive
          # fleet is out of scope by ruling, 2026-10-07).
          cgroup="/sys/fs/cgroup/system.slice/tq-agent-pool.service"
          agents=0
          if [ -r "$cgroup/cgroup.procs" ]; then
            while read -r pid; do
              comm=$(cat "/proc/$pid/comm" 2>/dev/null) || continue
              case "$comm" in crush*) agents=$((agents + 1)) ;; esac
            done <"$cgroup/cgroup.procs"
          fi

          # Newest per-task log (which agent last touched work, and when):
          # the freeze-25 attribution ask "which agent, which phase".
          log_dir="/home/${primaryUser}/.local/state/tq/logs"
          latest_line=$(find "$log_dir" -maxdepth 1 -type f -printf '%T@ %f\n' 2>/dev/null | sort -nr | head -n 1 || true)
          latest_task=$(printf '%s' "$latest_line" | cut -d' ' -f2-)
          latest_mtime=$(printf '%s' "$latest_line" | cut -d' ' -f1 | cut -d. -f1)
          case "$latest_mtime" in '''|*[!0-9]*) latest_mtime=0 ;; esac
          # Prom label safety: drop anything outside a conservative charset.
          latest_task=$(printf '%s' "$latest_task" | tr -dc 'A-Za-z0-9._-')

          {
            echo "# HELP tq_pool_unit_io_read_bytes Cumulative disk read bytes of the tq-agent-pool unit cgroup (systemd IOAccounting; resets on unit restart)"
            echo "# TYPE tq_pool_unit_io_read_bytes counter"
            echo "tq_pool_unit_io_read_bytes $read_bytes"
            echo "# HELP tq_pool_unit_io_write_bytes Cumulative disk write bytes of the tq-agent-pool unit cgroup (systemd IOAccounting; resets on unit restart)"
            echo "# TYPE tq_pool_unit_io_write_bytes counter"
            echo "tq_pool_unit_io_write_bytes $write_bytes"
            echo "# HELP tq_pool_agents_active crush agent processes live in the tq-agent-pool cgroup right now"
            echo "# TYPE tq_pool_agents_active gauge"
            echo "tq_pool_agents_active $agents"
            echo "# HELP tq_pool_task_log_latest_mtime_seconds mtime of the newest per-task tq log file"
            echo "# TYPE tq_pool_task_log_latest_mtime_seconds gauge"
            echo "tq_pool_task_log_latest_mtime_seconds{task=\"$latest_task\"} $latest_mtime"
            echo "# HELP tq_pool_device_io_read_bytes_total Per-device cumulative read bytes of the tq-agent-pool cgroup (io.stat major:minor device)"
            echo "# TYPE tq_pool_device_io_read_bytes_total counter"
            echo "# HELP tq_pool_device_io_write_bytes_total Per-device cumulative write bytes of the tq-agent-pool cgroup (io.stat major:minor device)"
            echo "# TYPE tq_pool_device_io_write_bytes_total counter"
          } >"$TMP"
          if [ -r "$cgroup/io.stat" ]; then
            awk '{
              dev=$1
              for (i=2; i<=NF; i++) {
                split($i, kv, "=")
                if (kv[1] == "rbytes") print "tq_pool_device_io_read_bytes_total{device=\"" dev "\"} " kv[2]
                if (kv[1] == "wbytes") print "tq_pool_device_io_write_bytes_total{device=\"" dev "\"} " kv[2]
              }
            }' "$cgroup/io.stat" >>"$TMP"
          fi
          mv "$TMP" "$OUT"
        '';
      };

      # Entry-gate band: io-PSI some avg10 at or above this refuses the
      # pool start. 30% matches the migrate-_ entry-gate row (the storm is
      # already self-sustaining at that band; freeze-25's plateau sat at
      # ~34 under a wedged sdb1).
      psiGatePercent = 30;

      # The pool's entry-gate verdict on disk: the gate WRITES this file on a
      # refusal and REMOVES it on an admit (pkgs/maintenance-entry-gate.nix
      # --refusal-stamp), so "exists" always means "the LAST gate verdict for
      # this unit was a storm refusal". It lives in the pool unit's own state
      # dir (StateDirectory on the unit: created before ExecCondition runs, so
      # the very first gated start can already stamp). Reader:
      # tq-agent-pool-repull below.
      entryGateStamp = "/var/lib/tq-agent-pool/entry-gate.refused";

      # The pool's ExecCondition leg around the shared entry gate, the
      # btrfsGcAdmission / btrbkAdmission contract (platforms/nixos/system/
      # btrfs-health.nix, snapshots.nix). Only the gate's REFUSE verdict (1)
      # is a skip. Every other non-zero exit (a usage error 64, a gate that
      # cannot run) escalates to 255, because ExecCondition reads ANY exit
      # 1-254 as a clean skip (live-probed on systemd 262): unmapped, a
      # broken gate would hold the pool down behind a green Gatus check.
      tqPoolAdmission = pkgs.writeShellApplication {
        name = "tq-pool-admission";
        runtimeInputs = [ pkgs.maintenance-entry-gate ];
        text = ''
          set -uo pipefail
          rc=0
          maintenance-entry-gate "$@" || rc=$?
          case "$rc" in
            0) exit 0 ;;
            1) exit 1 ;;
            *) exit 255 ;;
          esac
        '';
      };

      # Re-pull helper for a gate-skipped unit: restart <unit> when it is NOT
      # running and the entry gate's stamp says its last verdict was a
      # refusal. Generic on purpose (--unit/--stamp): any unit gated by
      # `maintenance-entry-gate --refusal-stamp` can ride it.
      tqGateRepull = pkgs.writeShellApplication {
        name = "tq-agent-pool-repull";
        runtimeInputs = [ pkgs.systemd ];
        text = ''
          if [ "$#" -ne 4 ]; then
            echo "usage: tq-agent-pool-repull --unit UNIT --stamp PATH" >&2
            exit 64
          fi
          if [ "$1" != "--unit" ] || [ "$3" != "--stamp" ]; then
            echo "usage: tq-agent-pool-repull --unit UNIT --stamp PATH" >&2
            exit 64
          fi
          unit=$2
          stamp=$4

          # Running (or mid-start): nothing to pull.
          if systemctl is-active --quiet "$unit"; then
            exit 0
          fi
          # Not running WITHOUT a refusal stamp = stopped by hand, or admitted
          # and then failed on its own (config error, journal lock, OOM).
          # Both must stay exactly as they are: a manual stop has to stick,
          # and a genuine crash-loop belongs in the failed state that alerts.
          if [ ! -e "$stamp" ]; then
            echo "tq-agent-pool-repull: $unit is not running and its last entry-gate verdict was not a refusal - leaving it alone" >&2
            exit 0
          fi
          echo "tq-agent-pool-repull: $unit is down behind entry-gate refusals and the gate admits again - restarting it"
          # A skipped unit is inactive, not failed, and an unloaded unit
          # answers reset-failed with an error; the start below is the point.
          systemctl reset-failed "$unit" || true
          systemctl start --no-block "$unit"
        '';
      };
    in
    {
      config = lib.mkIf cfg.enable {
        services.tq-agent-pool = {
          package = lib.mkDefault tqPkg;
          # The gate in a scope of its own (tqVerifyWrapper above). One argv
          # token: the pool splits the line itself.
          extraArgs = [
            "--verify-wrapper"
            tqVerifyWrapper
          ];

          # The pool execs agents that commit as this user; the synthetic
          # upstream "tq" user would have no repos, git identity or crush
          # config. Browser-history-agent precedent (User = primaryUser).
          user = lib.mkDefault primaryUser;
          group = lib.mkDefault "users";

          # Journal on the mirrored HDD pool, snapshotted nightly by
          # btrbk-pool (subvolume created by tq-storage-dir below).
          dbPath = lib.mkDefault "/mnt/pool/services/tq/tq.db";

          # Calibrated from the live round-9 dogfood window (2026-09-08):
          # the manually-run pool that validated review/status semantics.
          # Model comes from each repo's .crushrc (managed block pins for
          # CV/go-taskqueue; SystemNix's own slot line, which carries
          # --think) — a pool-level --model would reset reasoning effort
          # (bootstrap.go comment).
          poolSettings = lib.mkDefault {
            projects-dir = "/home/${primaryUser}/projects";
            repos = "CV,SystemNix,go-taskqueue";
            # 3 = one agent per repo in parallel (project-exclusive still
            # paces each repo to one in-flight task; GLM-5.3-Flash is
            # cheap, daily-budget remains the real spend cap)
            concurrency = "3";
            interval = "5m";
            # 180m, raised from 90m (2026-10-27): the worker applies ONLY this
            # pool-level cap (worker.go runCtx WithTimeout) and ignores the
            # harvest's per-batch payload timeout_minutes — every 3-item
            # batch is sized 90m by the harvest, so a 90m cap equals the
            # batch size with ZERO headroom: 000001a17c7ec688 dead-lettered
            # on its only real run (item 1 alone consumed ~87 min in
            # live-telemetry waits: query-engine visibility lag, rule-flip
            # poll, Discord delivery proof — items 2-3 were complete but
            # uncommitted at the wall). Same death class as the 45m wall on
            # 000001a13d2037332 (fixed by the 2026-10-15 bump) and the
            # skipped heavy build legs of 000001a1385cefde. 2× the harvest
            # sizing absorbs one slow live-verification leg plus
            # environmental burns (dirty-tree preflight requeues,
            # lease-expiry reclaims).
            task-timeout = "180m";
            max-per-tick = "3";
            daily-budget = "30";
            repo-interval = "go-taskqueue=10m";
            dlq-backoff = "30m";
            # DLQ repair loop (2026-10-01 queue-health plan M3): without it,
            # dead letters landfill with zero autopsies — 317 dead across
            # 676 tasks, 167 the gitignored-vendor gofmt class whose
            # auto-dismiss never ran. dlqfix mints ONE autopsy per dead
            # agent task (dedup forever) and auto-dismisses gate-artifact
            # deaths with shipped proof.
            "dlq-fix" = "true";
            # NO done-preflight key here yet: the claim-time done gate is
            # implemented in go-taskqueue master but UNPUSHED (ahead 13 —
            # docs/todo/upstream.md), and tq FAILS FAST on unknown settings
            # keys, so this key crash-looped the pool on locked 0.3.1
            # (2026-10-07 deploy). Re-add `"done-preflight" = "true";` at the
            # post-push consumption step (TODO_LIST.md → upstream.md).
            # Owner-session park (2026-10-12, C15.3 two-writer policy):
            # repos holding a LIVE owner crush session park their pending
            # tasks for 15m instead of claiming into the owner's worktree
            # (claim/conflict/requeue churn → visible, attempt-free parks).
            # The flag is DEFAULT-ON upstream from the 2026-10-12 commit,
            # so the policy activates at the next `nix flake update
            # go-taskqueue`; add `"owner-session-park" = "true";` at that
            # same consumption step to pin it explicitly (before the lock
            # moves, the key would fail-fast the pool like done-preflight).
            yolo = "true";
            "project-exclusive" = "true";
            review = "true";
            # Close the Flash-workforce loop (proposed 2026-09-10):
            # request_changes verdicts mint fix tasks, and every 5
            # completions per repo mint a done-prompt status report that
            # appends next TODO items — the pool keeps feeding itself.
            "review-autofix" = "true";
            "status-every" = "5";
            # Second conversation turn per task: the brutal self-review +
            # per-task status report (2026-09-10 loops).
            "task-closeout" = "true";
            "log-dir" = "/home/${primaryUser}/.local/state/tq/logs";
            "log-dir-max-age" = "168h";
            # Dead letters + budget exhaustion → PapDashboard (raw Gatus
            # pairs get LLM insight enrichment there; key rides the
            # tq-agent-pool-env sops template).
            "alert-url" = "http://127.0.0.1:${toString ports.papdashboard}";
          };

          serve = {
            enable = lib.mkDefault true;
            addr = lib.mkDefault "127.0.0.1:${toString ports.tq}";
          };

          # CRUSH-SERVER FLIP (staged 2026-11-01, NOT active — the locked
          # go-taskqueue rev 07a396ca predates the upstream
          # `crushServerSocket` option, and the 2026-10-07 done-preflight
          # rule says version-coupled keys land WITH their lock bump, never
          # earlier: an unknown option here crash-loops BOTH units).
          # ACTIVATE in the same change as `nix flake lock --update-input
          # go-taskqueue` past 2026-11-01 (option + keeper shipped in the
          # SUPERB adoption wave):
          #   crushServerSocket = "/mnt/pool/services/tq/crush-pool.sock";
          # Then watch ONE routed wave (tq tasks, DLQ empty, attempts sane,
          # closeout facts) per docs/services/tq.md; rollback = remove the
          # line (in-process runs return, zero residue). L4 fleet ruling
          # sheet: go-taskqueue docs/planning/2026-11-01_19-50_L4-*.md.
        };

        # tq CLI on PATH for the operator (tq stats / dlq / tail / rescue)
        # — TQ_DB session var for lars points it at the pool journal.
        environment.systemPackages = [ cfg.package ];

        # The pool mounts nofail — systemd-tmpfiles could create the dir on
        # the ROOT filesystem under the /mnt/pool mountpoint before the pool
        # is up (contaminating the NVMe). This oneshot runs only while the
        # pool is actually mounted (RequiresMountsFor fails loudly on a
        # detached DAS) and creates the subvolume with the primary-user
        # ownership both units need (bank-sync-storage-dir pattern).
        systemd.services.tq-storage-dir = {
          description = "Create tq journal directory on the HDD pool";
          wantedBy = [ "multi-user.target" ];
          unitConfig.RequiresMountsFor = [ "/mnt/pool/services/tq" ];
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = "root";
              RemainAfterExit = true;
            }
            (harden {
              # subvolume create needs CAP_SYS_ADMIN, chown CAP_CHOWN, and
              # the re-run chmod on an already-chowned dir CAP_FOWNER;
              # harden{}'s empty bounding set would EPERM all of them.
              CapabilityBoundingSet = "CAP_SYS_ADMIN CAP_CHOWN CAP_FOWNER CAP_DAC_OVERRIDE";
              ReadWritePaths = [ "/mnt/pool/services" ];
            })
            (serviceOneshotDefaults { })
          ];
          script = ''
            dir=/mnt/pool/services/tq
            if [ ! -e "$dir" ]; then
              # Subvolume (not plain dir) so btrbk-pool can snapshot it —
              # mirrors the atticd/bank-sync pool placement. Falls back to
              # a plain dir only on non-btrfs filesystems.
              if ! ${pkgs.btrfs-progs}/bin/btrfs subvolume create "$dir"; then
                mkdir -p "$dir"
              fi
            else
              mkdir -p "$dir"
            fi
            chmod 0770 "$dir"
            chown ${primaryUser}:users "$dir"
          '';
        };

        # Seed/enforce the dogfood rails: .tq-verify (verify gate) + the
        # .crushrc managed block (autonomy + model pin) in every harvested
        # repo, committed as the primary user (never pushed). Idempotent —
        # re-runs converge. --no-run = ensure + report, the pool runs as
        # its own unit. SystemNix gets an explicit verify gate; repos
        # without one complete tasks without proof (bootstrap WARN).
        systemd.services.tq-bootstrap = {
          description = "tq bootstrap — ensure dogfood rails (.tq-verify, .crushrc) in harvested repos";
          # Purely local (TODO_LIST parse + git commits in $HOME repos) — no
          # network-online dependency. Failure tolerance is deliberate: the
          # pool does NOT depend on this unit (a failed bootstrap costs
          # verify rails, not the pool), failures alert via onFailure, and
          # the deploy.sh provisioner loop re-runs it every deploy
          # (idempotent --no-run; no RemainAfterExit so restart = re-run).
          after = [
            "tq-storage-dir.service"
            "mnt-pool.mount"
          ];
          wantedBy = [ "multi-user.target" ];
          # Skip cleanly (result=condition) while the pool is detached — the
          # atticd-bootstrap treatment (attic.nix). The old
          # RequiresMountsFor made the unit result=dependency at every boot
          # and exit-4 at every switch while the DAS was away: a failed
          # bootstrap costs verify rails only (deliberate low-stakes, this
          # comment block) and deploy.sh re-runs it idempotently every
          # deploy, so the failure was pure noise on top of atticd/daemon
          # failures that DO carry signal. With the pool mounted but the
          # dir missing, the condition passes only when tq-storage-dir did
          # NOT create it — a real failure stays loud. Ordering note: after
          # mnt-pool.mount (ordering-only) avoids the slow-DAS wrong-skip
          # where the condition runs before the mount lands.
          unitConfig.ConditionPathIsDirectory = [ "/mnt/pool/services/tq" ];
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          inherit onFailure;
          serviceConfig = lib.mkMerge [
            {
              Type = "oneshot";
              User = primaryUser;
              Group = "users";
              Environment = [
                "TQ_DB=${toString cfg.dbPath}"
                # Verify gate + agent-run go commands inherit THIS env (not the
                # fish session): jsonv2-requiring repos dead-letter without it
                # (tq facts 2903/2987/2996-3001). Mirrors home.nix
                # sessionVariables for the systemd context.
                "GOEXPERIMENT=jsonv2"
              ];
              ExecStart = [
                # Two invocations = two model tiers (auto-debug directive
                # 2026-11-24, SystemNix tier upgraded to GLM-5.4 the same
                # day): SystemNix — the repo every incident-minted fix task
                # targets — runs the FULL glm-5.4 flagship so AI-debugged
                # problems get the high-quality tier, while CV +
                # go-taskqueue keep the cheap Flash pin for backlog
                # harvesting. The daily budget remains the spend cap either
                # way. Bootstrap converges each listed repo's .crushrc
                # managed block idempotently; repos not named in an
                # invocation are untouched by it.
                #
                # SystemNix gets NO --model: its large-slot line (with the
                # `--think` that actually enables reasoning at request build
                # time — see .crushrc) is repo-owned, because this template
                # cannot render --think and a block-written line would
                # silently drop it on every deploy. Consequence: tq doctor's
                # crush-pin check WARNs "managed block pins no
                # --reasoning-effort" for SystemNix — accepted, and the
                # upstream row (docs/todo/upstream.md) tracks a --think /
                # extra-slot-flags flag for bootstrap.
                (lib.escapeShellArgs [
                  (lib.getExe' cfg.package "tq")
                  "bootstrap"
                  "CV"
                  "go-taskqueue"
                  "--projects-dir"
                  "/home/${primaryUser}/projects"
                  "--model"
                  "zai/glm-5.3-flash"
                  "--no-run"
                ])
                # GLM-5.4 (2026-11-24): z.ai's Loop-Transformer flagship.
                # Model + thinking live in the repo's .crushrc (see above);
                # this invocation only keeps the rails: autonomy block,
                # verify gate, metrics-off.
                (lib.escapeShellArgs [
                  (lib.getExe' cfg.package "tq")
                  "bootstrap"
                  "SystemNix"
                  "--projects-dir"
                  "/home/${primaryUser}/projects"
                  "--verify"
                  "SystemNix=nix flake check --no-build"
                  "--no-run"
                ])
              ];
              # Rails are repo-local git commits; read/write inside $HOME
              # is the point (upstream pool hardening class).
              NoNewPrivileges = true;
              ProtectSystem = "full";
              ProtectKernelTunables = true;
              ProtectKernelModules = true;
              ProtectKernelLogs = true;
            }
            (serviceOneshotDefaults { })
          ];
        };

        systemd.services.tq-agent-pool = {
          # late-applications (2026-10-26 ordering-cycle class fix):
          # membership + mkForce over the upstream go-taskqueue module's
          # multi-user default replaces the old after=multi-user.target
          # edge — same post-boot placement, no backward edge into the
          # boot transaction (the gitea-runner deleted-start-job class).
          wantedBy = lib.mkForce [ "late-applications.target" ];
          after = [
            "tq-storage-dir.service"
            # Boot-transaction bound (2026-10-19, stability trio item 1):
            # boot 0 (2026-10-18) held the boot ~2min because the PSI entry
            # gate REFUSED into the upstream Restart=on-failure contract
            # (RestartSec=30s refire ×5 until a refusal passed) and each
            # auto-restart kept this unit "activating" INSIDE the boot
            # target's wait set. late-applications membership moves the pool
            # PAST the transaction (llama-chat 2026-10-17 / netbird 2026-10-17
            # pattern, 2026-10-26 class fix): deploy restart coverage is
            # unchanged (is-enabled sees the wants symlink), the gate still
            # refuses storm entries at EVERY start attempt (boot, deploy,
            # manual). Since 2026-12-19 a refusal is an ExecCondition SKIP
            # (the gate line in serviceConfig), so a storm boot no longer
            # churns here at all; the placement stays as the bound for the
            # refire churn of a genuine crash loop. The 2026-10-19 rejection
            # of that skip (no retry-until-calm at deploy time, a boot-pulled
            # unit stranded until the next deploy unless a re-pull leg is
            # built) was answered by tq-agent-pool-repull (2026-12-12, now
            # the gate's only retry). Rejected alternative kept: RestartSec
            # backoff holds the transaction LONGER (gaps overshoot the calm
            # window) and delays pool start.
          ];
          wants = [ "tq-storage-dir.service" ];
          # docs/agents/integration-registry.md step 5: start-limit bounds + onFailure on every service.
          # Sized on 2026-10-14 for the gate's refuse-and-refire loop: at
          # RestartSec=30s the upstream burst 5 / 300s exhausted in one
          # 2.5-min PSI storm and left the pool dead until the next deploy
          # (live 2026-10-14 12:41). The gate is an ExecCondition skip since
          # 2026-12-19 and spends no start, so the budget now bounds a
          # GENUINE crash-loop only (40 x RestartSec=30s, about 20 min to
          # failed + OnFailure + the Gatus check). Kept at 40 / 1800 and not
          # the house 5 / 300: tq-agent-pool-repull starts the pool at most
          # once a minute (30 per window, under the burst), and a start that
          # loses the shared-journal lock at boot (`database is locked`, the
          # 2026-11-25 seed) keeps a 20-min retry instead of 2.5.
          # Upstream ALSO sets serviceConfig.startLimitBurst — systemd ignores
          # keys in [Service] (journal "Unknown key" warnings); [Unit] wins.
          startLimitBurst = 40;
          startLimitIntervalSec = 1800;
          # ~/projects writer (2026-10-28 projects-subvol plan D6): agents
          # walk + commit repos under ~/projects — fail loud when the Samsung
          # subvol mount is absent instead of shadow-writing the stale @ copy.
          # Conditional on the mount being declared (VM/test hosts unaffected;
          # the pool DB side stays gated on /mnt/pool via tq-storage-dir).
          unitConfig.RequiresMountsFor =
            lib.optionals (builtins.hasAttr "/home/lars/projects" config.fileSystems)
              [ "/home/lars/projects" ];
          inherit onFailure;
          # PapDashboard bridge key — systemd reads this as PID 1, so the
          # root-owned 0400 template stays unreadable to the pool process
          # tree except through the injected env (deliberately a DEDICATED
          # template: agent payloads inherit the environment).
          serviceConfig = lib.mkMerge [
            {
              EnvironmentFile = [ config.sops.templates."tq-agent-pool-env".path ];
              # GOEXPERIMENT must match the interactive session (home.nix):
              # the verify gate and agent-run go commands inherit THIS env
              # (jsonv2 build-constraint dead-letter class).
              Environment = [
                "GOEXPERIMENT=jsonv2"
                # What `systemd-run --user` needs from a system unit
                # (tqVerifyWrapper): without the two the wrapper returns 1
                # on every gate, which burns attempts instead of reading as
                # a dead gate. Proven from a transient unit shaped like this
                # one, with and without them.
                "XDG_RUNTIME_DIR=/run/user/${toString poolUid}"
                "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/${toString poolUid}/bus"
              ];
              # The pool's children are LLM agents + builds: generous memory
              # ceiling (2 concurrent agents) and CPU headroom beyond the
              # harden{} 200% default, lowest-but-one BFQ tier like the other
              # build machinery.
              MemoryMax = "8G";
              # The swap bound that makes the ceiling real (2026-12-14 movie
              # storm): with no swap limit the pool ran 7.2G resident PLUS
              # 16.5G in zram against this 8G cap (1.7M max-events), so its
              # three agents' evals and Go builds thrashed the whole box
              # instead of failing inside their own cgroup. Past 4G of swap
              # the cgroup's own OOM ends its biggest task; the desktop and
              # the services keep their memory. Same doctrine as the user
              # slice's MemorySwapMax in boot.nix.
              MemorySwapMax = "4G";
              CPUQuota = "400%";
              # Freeze-25 IO discipline: cumulative cgroup accounting feeds
              # tq-pool-io-metrics; the SHARED entry gate refuses starts into
              # a live io-PSI storm (crash-loop amplifier class). Behavior-
              # preserving consolidation 2026-10-17: same band (30), trip
              # window off (a policy choice, see the header comment).
              IOAccounting = true;
              # Home of the entry gate's refusal stamp (entryGateStamp): the
              # dir exists before ExecCondition, so a gated start can record
              # its verdict from the very first attempt.
              StateDirectory = "tq-agent-pool";
              # Spelled out, not left to systemd's default (0755): the dir
              # belongs to the pool user, and tqGateRepull below reads the
              # stamp as capability-less root (harden{} drops every
              # capability), so it reaches the file only through this
              # directory's world-search bit. 0700 or 0750 would hide the
              # stamp from it and the re-pull would go silently inert. Pinned
              # by tests/test-tq-agent-pool.nix.
              StateDirectoryMode = "0755";
              # The PSI entry gate as an ExecCondition skip (2026-12-19, the
              # third "tq Agent Pool Service" regression): a refusal exits 1
              # and the unit lands inactive, not failed. No start of the
              # budget is spent, no OnFailure fires, the Gatus failed-state
              # check stays quiet, and tq-agent-pool-repull.timer restarts
              # the pool in the first calm minute. The failed state, and
              # with it the Gatus check, is left to a pool that was ADMITTED
              # and then died. Until this the gate was an ExecStartPre
              # failure: 40 refusals spent the start budget in 20 min and
              # the unit sat start-limit-hit until the 5-min re-pull found
              # calm, so every storm longer than that paged (2026-12-19:
              # first refusal 01:39, start-limit-hit 01:59, re-pulled 02:10,
              # alert and a regression task anyway). Pinned by
              # tests/test-tq-agent-pool.nix.
              ExecCondition = "${lib.getExe tqPoolAdmission} --name tq-agent-pool --psi-max ${toString psiGatePercent} --trip-window-min 0 --refusal-stamp ${entryGateStamp}";
            }
            ioTier.build
          ];
        };

        systemd.services.tq-serve = {
          after = [ "tq-storage-dir.service" ];
          wants = [ "tq-storage-dir.service" ];
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          inherit onFailure;
          serviceConfig = lib.mkMerge [
            # WAL/SHM siblings need write access to the DB dir even for a
            # read-only dashboard process.
            { ReadWritePaths = [ "/mnt/pool/services/tq" ]; }
            (harden { MemoryMax = "512M"; })
            (serviceDefaults { })
            ioTier.background
          ];
        };

        # tq write API (upstream ADR-0008/ADR-0021): token-gated POST
        # /api/v1/tasks + /api/v1/errors on loopback. THE ingestion surface
        # of the auto-debug pipeline — gatus-alert-relay forwards gated
        # failing health checks here as incident reports, the
        # problems.<domain> beacon route feeds browser client errors, and
        # the pool's incident policy mints hot-band (120) agent fix tasks
        # from the recorded error.observed facts (regressions at machine
        # band 150). Loopback-only by design: external producers ride the
        # Caddy route, which injects the bearer token server-side.
        systemd.services.tq-api = {
          description = "tq write API (task enqueue + incident error reports)";
          documentation = [ "https://github.com/larsartmann/go-taskqueue" ];
          after = [ "tq-storage-dir.service" ];
          wants = [ "tq-storage-dir.service" ];
          # tq-storage-dir has the implicit pool-recovery gating; this unit
          # (vHost.layer = "none") does not — the mount-gating audit requires
          # explicit gating here or the detached-DAS boot 226-loops on the
          # missing journal dir (tq-storage-dir's harden pattern).
          unitConfig.RequiresMountsFor = [ "/mnt/pool/services/tq" ];
          startLimitBurst = 5;
          startLimitIntervalSec = 300;
          inherit onFailure;
          serviceConfig = lib.mkMerge [
            # Error facts append to the SAME journal the pool and serve
            # fold; WAL siblings need dir write even for this appender.
            { ReadWritePaths = [ "/mnt/pool/services/tq" ]; }
            (harden { MemoryMax = "192M"; })
            (serviceDefaults { })
            ioTier.background
            {
              User = primaryUser;
              Group = "users";
              # Token arrives via TQ_API_TOKEN from the root-owned
              # tq-api-env template (the api flag defaults to that env).
              # --read-model=false: serve owns the .readmodel.db fold lock;
              # the write API needs no projection sidecar.
              EnvironmentFile = [ config.sops.templates."tq-api-env".path ];
              ExecStart = lib.escapeShellArgs [
                (lib.getExe' cfg.package "tq")
                "api"
                "--addr"
                "127.0.0.1:${toString ports.tqApi}"
                "--db"
                (toString cfg.dbPath)
                "--read-model=false"
              ];
            }
          ];
        };

        # IO-attribution collector for the pool cgroup (discordsync-io-metrics
        # pattern): 60s oneshot writing tq_agent_pool_io.prom so a repeat of
        # the freeze-25 ~864 GB morning is attributable in one Prom query
        # (which unit, which device, how many live agents, newest task).
        systemd.services.tq-pool-io-metrics = {
          description = "tq-agent-pool disk-I/O textfile collector for node_exporter";
          inherit onFailure;
          serviceConfig = lib.mkMerge [
            (harden {
              MemoryMax = "64M";
              # Sticky-dir rename over a foreign-owned prom (mail-relay class).
              CapabilityBoundingSet = "CAP_FOWNER";
            })
            (serviceOneshotDefaults { })
            {
              Type = "oneshot";
              ExecStart = lib.getExe tqPoolIoMetrics;
              ReadWritePaths = [ textfileDir ];
            }
          ];
        };

        systemd.timers.tq-pool-io-metrics = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "45s";
            OnUnitActiveSec = "60s";
          };
        };

        # Storm re-pull (2026-12-12, the "tq Agent Pool Service" regression,
        # tasks 000001a21238adac2 / 000001a263f69551b): the retry leg of the
        # pool's entry gate. History: as an ExecStartPre failure every healthy
        # gate refusal was a FAILED start and each one spent one of the 40
        # starts per 1800 s of the pool unit's budget. A storm that outlasted
        # the budget (20 min in theory, 40 x RestartSec=30s; 28 min live on
        # 2026-12-08, the storm's own stalls stretching the gaps) therefore
        # ended in start-limit-hit with NOTHING to pull the pool back once
        # calm: 2026-11-25 09:19 -> 11:20 (2 h) and 2026-12-08 19:19 ->
        # 2026-12-11 08:14 (2 d 13 h; every deploy in between was refused,
        # so the runbook's "next deploy restarts it" only holds for deploys
        # that actually switch). A deploy ATTEMPT made it quieter, not
        # better: deploy.sh's blanket reset-failed clears the failed flag
        # WITHOUT starting the unit, so the pool sat inactive with a green
        # failed-state check.
        #
        # This timer closed that (live 2026-12-19: start-limit-hit 01:59:11,
        # re-pulled 02:10:00), but the failed window in between still paged
        # Gatus and minted a regression task. Since 2026-12-19 the gate is an
        # ExecCondition skip (no failed state, no start spent) and this timer
        # is its ONLY retry: every minute it asks the SAME entry gate
        # (ExecCondition: a storm-time tick skips for free) and, when calm,
        # restarts the pool IFF it is not running AND its last gate verdict
        # was a refusal (the stamp). The stamp condition is what keeps a
        # genuine crash-loop loud: a pool that was ADMITTED and then failed
        # on its own carries no stamp and stays failed exactly as before, so
        # the Gatus "tq Agent Pool Service" check keeps meaning "failed",
        # never "paused by a storm". A manual `systemctl stop` of a running
        # pool is equally untouched (running implies its last verdict was an
        # admit, i.e. no stamp).
        systemd.services.tq-agent-pool-repull = {
          description = "Restart tq-agent-pool in the first calm minute after an entry-gate refusal";
          serviceConfig = lib.mkMerge [
            (harden { MemoryMax = "64M"; })
            (serviceOneshotDefaults { })
            {
              Type = "oneshot";
              # Same band as the pool's own gate: a re-pull tick only counts
              # when the pool's gate would admit right now.
              ExecCondition = "${lib.getExe pkgs.maintenance-entry-gate} --name tq-agent-pool-repull --psi-max ${toString psiGatePercent} --trip-window-min 0";
              ExecStart = "${lib.getExe tqGateRepull} --unit tq-agent-pool.service --stamp ${entryGateStamp}";
            }
          ];
        };

        systemd.timers.tq-agent-pool-repull = {
          description = "Poll for a calm window to re-pull a storm-skipped tq-agent-pool";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            # Every minute: the pool's own restart loop no longer retries a
            # refusal, so this cadence IS the retry-until-calm contract.
            OnCalendar = "*:0/1";
            AccuracySec = "30s";
          };
        };

        # The shared textfile dir exists only while a module creates it —
        # the pool alone must not depend on discordsync/thermal-guard being
        # enabled (same sticky-dir tmpfiles rule, idempotent).
        systemd.tmpfiles.rules = [
          (mkStateDir textfileDir "1777" "nobody" "nogroup")
        ];

        # Service-integration registry entries: the pool liveness check +
        # the tq Dashboard check (serve-gated) + the homepage tile + the
        # tq vHost (Layer 2, gated on serve.enable) + system-health
        # monitoring of all three units. Replaces rows in caddy.nix /
        # gatus-config.nix / homepage.nix.
        services.integration = lib.optionalAttrs (options ? services.integration) {
          tq-agent-pool = {
            inherit (cfg) enable;
            vHost.layer = "none";
            monitored = true;
            checks = [
              # Pool liveness from the system-health collector: the pool has
              # no HTTP surface by design (same shape as postfix/fastflowlm).
              # Dead letters + budget exhaustion alert separately through the
              # PapDashboard bridge (alert-url in poolSettings).
              {
                name = "tq Agent Pool Service";
                group = "Development";
                url = "http://localhost:${toString config.services.prometheus.exporters.node.port}/metrics";
                interval = "2m";
                conditions = [
                  "[STATUS] == 200"
                  "[BODY] == pat(*system_service_state_failed{service=\"tq-agent-pool\"} 0*)"
                ];
                alert = "tq agent-pool unit failed — TODO_LIST harvest + agent execution halted (dashboard keeps serving from the journal). Check: systemctl status tq-agent-pool, journalctl -u tq-agent-pool -n 100.";
              }
            ];
            homepage = {
              name = "tq Agent Pool";
              group = "AI";
              href = "https://tq.${domain}";
              description = "TODO_LIST Harvest + Headless Crush Agents";
              icon = "opencode.png";
            };
          };
          tq-serve = {
            enable = cfg.serve.enable;
            subdomain = "tq";
            port = ports.tq;
            vHost.layer = "protected";
            monitored = true;
            # No homepage tile here on purpose: the tq dashboard's tile is
            # the tq-agent-pool entry above (same https://tq.<domain> href)
            # — tile-coverage opt-out; see integration.nix assertion.
            noDashboardTile = true;
            checks = [
              # Functional, not just liveness: the constant meta
              # description of the real dashboard shell (live-verified
              # against tq serve; the <title> carries a dynamic count).
              {
                name = "tq Dashboard";
                group = "Development";
                url = "http://localhost:${toString ports.tq}/";
                interval = "60s";
                conditions = [
                  "[STATUS] == 200"
                  "[RESPONSE_TIME] < 2000"
                  "[BODY] == pat(*Live, read-only projection of the tq task-queue journal*)"
                ];
                alert = "tq dashboard down — the agent-pool journal view at tq.home.lan is unreachable. Check: systemctl status tq-serve, journalctl -u tq-serve.";
              }
            ];
          };
          tq-bootstrap = {
            inherit (cfg) enable;
            vHost.layer = "none";
            monitored = true;
          };
          tq-api = {
            inherit (cfg) enable;
            # The problems.<domain> beacon vHost is HAND-WRITTEN in
            # caddy.nix (Caddy-injected bearer token + CORS + beacon.js
            # static — not expressible in the registry's vHost fan-out),
            # so this entry claims the subdomain/DNS/monitoring without
            # rendering a vHost itself.
            subdomain = "problems";
            vHost.layer = "none";
            port = ports.tqApi;
            monitored = true;
            # API-only error sink: no user-facing page (beacon.js is a
            # script asset) — tile-coverage opt-out with justification.
            noDashboardTile = true;
            checks = [
              {
                # 401 IS the healthy answer: the write API is
                # token-gated on EVERY route including healthz (upstream
                # ADR-0008 "no unauthenticated oracle") — 401 proves the
                # process is alive AND auth still enforced; 000/5xx = the
                # incident pipeline (gatus failures + client beacons →
                # agent fix tasks) is dark.
                name = "tq Write API";
                group = "Development";
                path = "/api/v1/healthz";
                conditions = [ "[STATUS] == 401" ];
                alert = "tq write API down or answering unauthenticated — the auto-debug incident pipeline is DARK (gatus failures and problems.home.lan beacons stop becoming agent fix tasks; relay logs 'tq-report=failed'). Check: journalctl -u tq-api -n 50; ss -ltn sport = :${toString ports.tqApi}.";
              }
            ];
          };
        };
      };
    };
}
