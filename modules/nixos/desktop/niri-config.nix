# Niri Wayland compositor: DRM health checks, GPU recovery, metrics
_: {
  flake.nixosModules.niri-config =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      cfg = config.services.niri-desktop;
      niriPkg = pkgs.niri-unstable;
      inherit (import ../../../lib/default.nix lib)
        harden
        hardenUser
        onFailure
        mkStateDir
        ;
      drmHealthcheck = pkgs.writeShellApplication {
        name = "niri-drm-healthcheck";
        runtimeInputs = [
          pkgs.procps
          pkgs.systemd
        ];
        text = builtins.readFile ../../../scripts/niri-drm-healthcheck.sh;
      };
      displayWatchdog = pkgs.writeShellApplication {
        name = "display-watchdog";
        runtimeInputs = [
          pkgs.procps
          pkgs.systemd
          pkgs.kbd
          pkgs.gawk # login-screen guard parses `loginctl list-sessions` with awk
        ];
        text = builtins.readFile ../../../scripts/display-watchdog.sh;
      };
    in
    {
      options.services.niri-desktop = {
        enable = lib.mkEnableOption "Niri Wayland compositor with XWayland support";
      };

      config = lib.mkIf cfg.enable {
        programs.niri = {
          enable = true;
          package = niriPkg;
        };

        # Disable niri-flake's polkit-kde-agent-1 — DMS (quickshell) owns the
        # polkit agent slot instead. Two independent reasons:
        #   1. The KDE agent is a QQC2 app whose Qt env cannot resolve its QML
        #      style: every auth request aborts with `qrc:/qml/QuickAuthDialog.
        #      qml: module "fusion" is not installed` → KCrash (the 2026-08-18
        #      gtk2 class, recurred as fusion 2026-10-03: 191 crash-loop
        #      restarts). Whenever a polkit prompt fires, the dialog never
        #      renders — GUI auth dead system-wide.
        #   2. It RACES DMS's native agent for the one registration slot:
        #      niri starts it (WantedBy=niri.service) seconds before DMS, and
        #      DMS's registration then fails with "An authentication agent
        #      already exists for the given subject" (journal 2026-10-04
        #      05:11) — so the BROKEN KDE agent is the sole registered agent.
        # DMS's agent (Quickshell.Services.Polkit, compiled into quickshell) is
        # immune to the QQC2 style class and renders in the shell theme.
        # Upstream-documented knob (niri-flake README: "If you prefer a
        # different polkit authentication agent"). POST-DEPLOY: restart the dms
        # user service (or re-login) — its startup registration failed while
        # the KDE agent still held the slot, and it does not retry.
        systemd.user.services.niri-flake-polkit.enable = false;

        systemd.tmpfiles.rules = [
          (mkStateDir "/var/lib/niri-drm-healthcheck" "0755" config.users.primaryUser "users")
          (mkStateDir "/var/lib/display-watchdog" "0755" "root" "root")
          (mkStateDir "/var/lib/niri-health-metrics" "0755" "root" "root")
        ];

        systemd = {
          user = {
            units =
              let
                # Read unit texts from the niri SOURCE tree (resources/), not
                # the built package output: readDir/readFile on a package
                # output forces niri's realization at eval time, so every
                # `nix eval` and `nix flake check --no-build` failed with
                # "path '<niri>.drv' is not valid" after each nixpkgs bump
                # until niri happened to be built (live 2026-09-06). Source
                # reads are pure. niri-flake installs
                # resources/{niri.service,niri-shutdown.target} verbatim except
                # one substitution (ExecStart=niri -> $out/bin/niri), replicated
                # below so the generated units stay byte-identical to the
                # packaged ones.
                resourceDir = "${niriPkg.src}/resources";
                unitFiles = builtins.readDir resourceDir;
                mkUnit =
                  name:
                  let
                    baseText = builtins.replaceStrings [ "ExecStart=niri" ] [ "ExecStart=${niriPkg}/bin/niri" ] (
                      builtins.readFile "${resourceDir}/${name}"
                    );
                    text =
                      if name == "niri.service" then
                        let
                          noBindsTo =
                            builtins.replaceStrings [ "BindsTo=graphical-session.target" ] [ "Wants=graphical-session.target" ]
                              baseText;
                          unitLimits =
                            builtins.replaceStrings
                              [ "[Unit]" ]
                              [
                                ''
                                    [Unit]
                                  StartLimitBurst=3
                                  StartLimitIntervalSec=60
                                  # Defense-in-depth against headless starts: the
                                  # user manager only has XDG_SESSION_ID in its
                                  # environment after a real SDDM login ran
                                  # `systemctl --user import-environment`
                                  # (NixOS's session wrapper imports it). A
                                  # lingering boot must NEVER run the compositor
                                  # — a headless niri blocks the next real login
                                  # with "A niri session is already running".
                                  ConditionEnvironment=XDG_SESSION_ID''
                              ]
                              noBindsTo;
                        in
                        unitLimits
                        # Restart=on-failure (not always): a CLEAN exit is the
                        # logout path (Mod+Shift+Q / session end). Restart=always
                        # respawns a headless niri after logout, which blocks the
                        # next SDDM login with "A niri session is already running".
                        # Crashes (signals, nonzero) still auto-restart.
                        + "\nRestart=on-failure\nRestartSec=2s\nOOMScoreAdjust=-1000\nLimitNPROC=infinity\nLimitNOFILE=524288\nIOSchedulingClass=best-effort\nIOSchedulingPriority=3\n"
                        + "\n[Install]\nWantedBy=graphical-session.target\n"
                      else
                        baseText;
                  in
                  {
                    inherit text;
                  };
              in
              lib.listToAttrs (
                map
                  (name: {
                    inherit name;
                    value = mkUnit name;
                  })
                  (
                    lib.filter (name: lib.hasSuffix ".service" name || lib.hasSuffix ".target" name) (
                      builtins.attrNames unitFiles
                    )
                  )
              );

            services.niri-drm-healthcheck = {
              description = "Detect niri DRM zombie state and restart niri";
              # Only run inside a real login session. The user manager only
              # carries XDG_SESSION_ID after niri-session ran
              # `systemctl --user import-environment` (pam_systemd sets it for
              # every session). Pre-login (lingering boot, SDDM greeter
              # manager) the healthcheck has nothing to heal — a niri restart
              # attempted there can only ever (re)start a HEADLESS niri, which
              # is exactly the 2026-08-18 amplifier: the healthcheck
              # restart-looped the zombie every 2 min. The script keeps its own
              # login-screen guard as defense-in-depth.
              unitConfig.ConditionEnvironment = "XDG_SESSION_ID";
              serviceConfig = lib.mkMerge [
                (hardenUser { MemoryMax = "256M"; })
                {
                  Type = "oneshot";
                  ExecStart = lib.getExe drmHealthcheck;
                }
              ];
            };

            # Sticky-env zombie gate (2026-11-24 logout-path incident, second
            # live occurrence of the 2026-08-18 black-screen class — full
            # forensics: docs/status/2026-11-24_22-35_zombie-*.md). The
            # wrapper's `systemctl --user import-environment` persists
            # XDG_SESSION_ID in the user manager FOREVER: after logout the
            # DEAD session's ID is still set, so niri.service's
            # ConditionEnvironment=XDG_SESSION_ID gate passes for
            # post-logout starts and a headless zombie niri blocks the next
            # SDDM login ("A niri session is already running"). Upstream
            # niri-session's teardown unsets WAYLAND_DISPLAY & friends but
            # NOT XDG_SESSION_ID — and it never runs when the wrapper itself
            # is killed at session close (sddm-helper's exit SIGTERMs the
            # whole session scope, live 21:35:26→21:35:27). So the scrub
            # rides the one teardown signal that does not depend on the
            # wrapper: PartOf propagates graphical-session.target's STOP to
            # this unit (same legal shape as focus-new-windows — PartOf is
            # not a pull edge, session-boot-audit-safe), and ExecStop scrubs
            # the sticky var. Stray post-logout starts then log the
            # ConditionEnvironment skip and stay dead; the manual recovery
            # recipe (StopUnit graphical-session.target) arms the gate as a
            # side effect. ExecStop HERE, not niri.service ExecStopPost: that
            # would strip the env on mid-session restarts and kill legitimate
            # Restart=on-failure heals (niri-drm-healthcheck). The target
            # never stops mid-session (niri.service only Wants= it; Wants
            # does not propagate stop), so the gate fires at real session
            # teardown only.
            services.niri-session-env-gate = {
              description = "Scrub sticky XDG_SESSION_ID from the user manager at graphical-session teardown";
              partOf = [ "graphical-session.target" ];
              wantedBy = [ "graphical-session.target" ];
              serviceConfig = lib.mkMerge [
                (hardenUser { MemoryMax = "64M"; })
                {
                  Type = "oneshot";
                  RemainAfterExit = true;
                  # No-op start: the unit exists for its ExecStop scrub.
                  ExecStart = "${pkgs.coreutils}/bin/true";
                  ExecStop = "${pkgs.systemd}/bin/systemctl --user unset-environment XDG_SESSION_ID";
                  TimeoutStartSec = "5s";
                }
              ];
            };

            timers.niri-drm-healthcheck = {
              description = "Check niri DRM health every 60 seconds";
              wantedBy = [ "timers.target" ];
              timerConfig = {
                OnBootSec = "60s";
                OnUnitActiveSec = "60s";
                AccuracySec = "10s";
              };
            };
          };

          services = {
            display-watchdog = {
              description = "Detect dead display (connected but no signal) and recover";
              path = [ pkgs.kbd ];
              inherit onFailure;
              serviceConfig = lib.mkMerge [
                {
                  Type = "oneshot";
                  ExecStart = lib.getExe displayWatchdog;
                  OOMScoreAdjust = -500;
                  Environment = [ "PRIMARY_USER=${config.users.primaryUser}" ];
                }
                (harden {
                  MemoryMax = "512M";
                  ReadWritePaths = [
                    "/sys/class/drm"
                    "/var/lib/display-watchdog"
                  ];
                })
              ];
            };

            niri-health-metrics = {
              description = "Niri compositor health metrics for node_exporter textfile";
              serviceConfig = lib.mkMerge [
                {
                  Type = "oneshot";
                  ExecStart =
                    let
                      healthMetricsScript = pkgs.writeShellApplication {
                        name = "niri-health-metrics";
                        runtimeInputs = [
                          pkgs.procps
                          pkgs.systemd
                          pkgs.gawk
                          pkgs.coreutils
                        ];
                        text = ''
                          OUT="/var/lib/prometheus-node-exporter/textfile_collectors/niri.prom"
                          TEXTFILE_DIR="/var/lib/prometheus-node-exporter/textfile_collectors"
                          mkdir -p "$TEXTFILE_DIR"
                          # Unique tmp per run (mktemp): a fixed .tmp name collides with stale
                          # foreign-owned leftovers in this sticky 1777 dir, and harden{} strips
                          # CAP_DAC_OVERRIDE so root cannot truncate a file owned by anyone else
                          # (live 2026-09-04: one manual run as lars left niri.prom.tmp behind and
                          # blocked this collector, and every deploy via Exited(4), for ~2 days).
                          # The unit's CAP_FOWNER + CAP_DAC_OVERRIDE (memory-emergency-guard
                          # precedent) are the belt-and-braces for the mv over OUT.
                          TMP="$(mktemp "$TEXTFILE_DIR/niri.prom.XXXXXX")"
                          chmod 644 "$TMP"
                          trap 'rm -f "$TMP"' EXIT

                          # State files for grace periods — prevent false alerts
                          # during niri's 2s auto-restart window (RestartSec=2s, StartLimitBurst=3)
                          # and during the logout window (session closes before niri exits).
                          # down_count ACCUMULATES (not consecutive — 2026-08-24 SDDM fix,
                          # see desktop_died below); down_boot records the boot_id so a
                          # reboot (state dir survives) cannot inherit the fire state.
                          STATE_DIR="/var/lib/niri-health-metrics"
                          mkdir -p "$STATE_DIR" 2>/dev/null || true
                          DOWN_COUNT_FILE="$STATE_DIR/down_count"
                          DOWN_BOOT_FILE="$STATE_DIR/down_boot"
                          ZOMBIE_COUNT_FILE="$STATE_DIR/zombie_count"

                          read_count() {
                            if [ -f "$1" ]; then
                              cat "$1" 2>/dev/null || echo 0
                            else
                              echo 0
                            fi
                          }

                          running=$(pgrep -x niri >/dev/null 2>&1 && echo 1 || echo 0)
                          # timeout N per the 2026-08-31 journal-stall doctrine:
                          # --since bounds the SCAN, timeout bounds the RUNTIME —
                          # a wedged journalctl must not stall this 30s collector
                          # (a stalled run leaves niri.prom stale and flips the
                          # freshness composite red, blinding every niri check).
                          # journalctl exits 1 when nothing matches — valid empty
                          # count, absorbed by the || true + :-0 fallback.
                          restarts=$(timeout 10 journalctl --grep "Started niri" _SYSTEMD_USER_UNIT=niri.service --since "10 min" --no-pager --output cat 2>/dev/null | wc -l || true)
                          restarts="''${restarts:-0}"
                          drm_errors=$(timeout 10 journalctl --grep "Permission denied|DeviceMissing" _SYSTEMD_USER_UNIT=niri.service -n 11 --since "30 sec ago" --no-pager --output cat 2>/dev/null | wc -l || true)
                          drm_errors="''${drm_errors:-0}"

                          # Detect whether a graphical session is expected (user logged in via SDDM).
                          # This distinguishes "intentionally headless" (SSH-only, no login) from
                          # "desktop died" (user has a session but niri crashed).
                          # Uses the same loginctl approach as display-watchdog.sh.
                          graphical_session=0
                          found=$(
                            loginctl list-sessions --no-legend 2>/dev/null |
                              awk '{print $1}' |
                              while IFS= read -r sid; do
                                c=$(loginctl show-session "$sid" -p Class --value 2>/dev/null || true)
                                t=$(loginctl show-session "$sid" -p Type --value 2>/dev/null || true)
                                if [ "$c" = "user" ] && { [ "$t" = "wayland" ] || [ "$t" = "x11" ]; }; then
                                  echo 1
                                fi
                              done
                          ) || found=""
                          case "$found" in *1*) graphical_session=1 ;; esac

                          # "Desktop died" = user has a graphical session but niri is not running.
                          # This is the only condition that warrants an alert — not "niri down"
                          # when the user simply hasn't logged in (intentionally headless).
                          #
                          # CUMULATIVE accumulation (2026-08-24 SDDM hard-down fix): the
                          # original logic required 2 CONSECUTIVE bad ticks and RESET the
                          # counter on every logged-out tick. The incident's login loop
                          # bounced the wayland session every 20-40s (display-watchdog
                          # restart), so two consecutive ticks never landed inside one bad
                          # window and the only alert path for "user locked out of the
                          # desktop" stayed silent for the whole outage. Now:
                          #   - bad tick (session=1, running=0): count++
                          #   - healthy tick (running=1): reset (proven recovery)
                          #   - logged-out tick: HOLD (fire state survives greeter gaps,
                          #     so a lockout pages until a login actually succeeds)
                          # A crash-restart blip still cannot fire: it contributes ONE bad
                          # tick before niri (RestartSec=2s) proves healthy and resets;
                          # sustained crash-looping is niri_crash_loop's job. State
                          # survives reboots, so a boot_id mismatch wipes it (the post-
                          # reboot greeter must NOT inherit the pre-reboot fire state).
                          desktop_died=0
                          if [ "$running" -eq 1 ]; then
                            rm -f "$DOWN_COUNT_FILE" "$DOWN_BOOT_FILE" 2>/dev/null || true
                          else
                            cur_boot="$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || true)"
                            stored_boot="$(cat "$DOWN_BOOT_FILE" 2>/dev/null || true)"
                            if [ -n "$cur_boot" ] && [ "$cur_boot" != "$stored_boot" ]; then
                              rm -f "$DOWN_COUNT_FILE" 2>/dev/null || true
                              printf '%s\n' "$cur_boot" > "$DOWN_BOOT_FILE" 2>/dev/null || true
                            fi
                            if [ "$graphical_session" -eq 1 ]; then
                              count=$(read_count "$DOWN_COUNT_FILE")
                              count=$((count + 1))
                              echo "$count" > "$DOWN_COUNT_FILE" 2>/dev/null || true
                            fi
                            count=$(read_count "$DOWN_COUNT_FILE")
                            if [ "$count" -ge 2 ]; then
                              desktop_died=1
                            fi
                          fi

                          # "Zombie session" = niri running with NO graphical session:
                          # a headless compositor. This is the exact 2026-08-18
                          # incident state — it blocks the next SDDM login with
                          # "A niri session is already running" (black screen).
                          # niri.service's ConditionEnvironment should make it
                          # unreachable; this metric is the tripwire if the class
                          # ever regresses. Grace: 2 consecutive checks so the
                          # seconds between logout-session-close and niri's clean
                          # exit don't page (Restart=on-failure doesn't respawn
                          # a clean logout exit).
                          zombie=0
                          if [ "$running" -eq 1 ] && [ "$graphical_session" -eq 0 ]; then
                            zcount=$(read_count "$ZOMBIE_COUNT_FILE")
                            zcount=$((zcount + 1))
                            echo "$zcount" > "$ZOMBIE_COUNT_FILE" 2>/dev/null || true
                            if [ "$zcount" -ge 2 ]; then
                              zombie=1
                            fi
                          else
                            rm -f "$ZOMBIE_COUNT_FILE" 2>/dev/null || true
                          fi

                          # "Crash loop" = niri restarted 3+ times in 10 min (StartLimitBurst=3).
                          crash_loop=0
                          if [ "$restarts" -ge 3 ]; then
                            crash_loop=1
                          fi

                          # AW watcher attach monitoring: the
                          # aw-watcher-window-wayland gate wrapper waits for the
                          # compositor socket indefinitely (2026-08-18 fix), but
                          # nothing verified the watcher actually ATTACHED once a
                          # graphical session exists — it can panic into
                          # start-limit-hit and stay dead for the whole session
                          # with zero alerting (live 2026-09-02: exit 101 ×3 →
                          # start-limit-hit within 1s). "Late" = graphical
                          # session active for >= 10 min while the watcher
                          # process is absent. NOTE: pgrep -x matches the
                          # truncated 15-char comm ("aw-watcher-wind") — the
                          # full name never matches (pgrep limitation; the
                          # utilization watcher runs as python, no collision).
                          AW_STATE_FILE="$STATE_DIR/aw_graphical_since"
                          aw_attached=0
                          if pgrep -x aw-watcher-wind >/dev/null 2>&1; then
                            aw_attached=1
                          fi
                          aw_watcher_late=0
                          if [ "$graphical_session" -eq 1 ]; then
                            if [ "$aw_attached" -eq 1 ]; then
                              rm -f "$AW_STATE_FILE" 2>/dev/null || true
                            else
                              now_epoch=$(date +%s)
                              aw_since=$(cat "$AW_STATE_FILE" 2>/dev/null || echo "")
                              if [ -z "$aw_since" ]; then
                                echo "$now_epoch" > "$AW_STATE_FILE" 2>/dev/null || true
                              else
                                aw_age=$((now_epoch - aw_since))
                                if [ "$aw_age" -ge 600 ]; then
                                  aw_watcher_late=1
                                fi
                              fi
                            fi
                          else
                            rm -f "$AW_STATE_FILE" 2>/dev/null || true
                          fi

                          # Config-staleness tripwire: the manager reads config.toml
                          # ONCE at process start (upstream v0.3.0), so a mid-session
                          # config deploy applies only at the NEXT manager start
                          # (next login). A literal restartTriggers-style restart is
                          # deliberately NOT wired: upstream re-runs the FULL restore
                          # on every process start under Restart=always — a
                          # mid-session restart replays the spawn storm. This metric
                          # makes the window observable instead: 1 = the running
                          # manager predates the deployed config. Revisit (add the
                          # restart trigger) once the upstream restore-once gate
                          # lands (docs/todo/upstream.md: niri-session-manager upstream).
                          mgr_config_stale=0
                          nsm_config="/home/${config.users.primaryUser}/.config/niri-session-manager/config.toml"
                          # `|| true` is LOAD-BEARING: pgrep exits 1 when the
                          # manager is not running, and pipefail + set -e then
                          # kill the whole collector BEFORE the .prom is
                          # written — the oneshot fails and blocks EVERY
                          # deploy at test-activation (Exited(4), live
                          # 2026-09-03 00:2x, 4+ failed deploys across two
                          # sessions before this was traced).
                          nsm_pid=$(pgrep -x niri-session-manager 2>/dev/null | head -1 || true)
                          if [ -n "$nsm_pid" ] && [ -f "$nsm_config" ]; then
                            cfg_mtime=$(stat -c %Y "$nsm_config" 2>/dev/null || echo 0)
                            mgr_start_line=$(ps -o lstart= -p "$nsm_pid" 2>/dev/null)
                            mgr_start=$(date -d "$mgr_start_line" +%s 2>/dev/null || echo 0)
                            if [ "$cfg_mtime" -gt 0 ] && [ "$mgr_start" -gt 0 ] && [ "$cfg_mtime" -gt "$mgr_start" ]; then
                              mgr_config_stale=1
                            fi
                          fi

                          {
                            echo "niri_running $running"
                            echo "niri_graphical_session $graphical_session"
                            echo "niri_desktop_died $desktop_died"
                            echo "niri_zombie $zombie"
                            echo "niri_crash_loop $crash_loop"
                            echo "niri_restarts_10m $restarts"
                            echo "niri_drm_errors_30s $drm_errors"
                            echo "niri_aw_watcher_attached $aw_attached"
                            echo "niri_aw_watcher_late $aw_watcher_late"
                            echo "niri_session_manager_config_stale $mgr_config_stale"
                          } > "$TMP"

                          mv "$TMP" "$OUT"
                        '';
                      };
                    in
                    "${healthMetricsScript}/bin/niri-health-metrics";
                }
                (harden {
                  CapabilityBoundingSet = "CAP_FOWNER CAP_DAC_OVERRIDE";
                  # 2G (2026-12-10, was 1G): the 10-min journal window charges
                  # page cache to the cgroup; 1G still forced cold re-reads on
                  # a busy journal (unit-budget thrash, stability.md).
                  MemoryMax = "2G";
                  ReadWritePaths = [
                    "/var/lib/prometheus-node-exporter/textfile_collectors"
                    "/var/lib/niri-health-metrics"
                  ];
                })
              ];
            };

            # Polkit agent SLOT-OWNERSHIP collector (2026-10-04 polkit report
            # §f.11): DMS registers org.freedesktop.PolicyKit1.AuthenticationAgent
            # once at startup and NEVER retries, so a deploy that touches the
            # race (niri-flake-polkit removal, dms restart) can leave a
            # graphical session with an UNOWNED agent slot — GUI auth silently
            # dead until a human hits a prompt. Runs as a USER unit (same scope
            # as niri-health-metrics) so the probe talks to its OWN session bus
            # — no machined proxy, no PAM-session burst, no root-vs-user-bus
            # DAC question. Session-aware like the post-deploy desktop probe
            # (scripts/post-deploy-check.sh): no graphical session → owned=1
            # is legitimate (SSH-only); only session-active + unowned pages.
            polkit-agent-metrics = {
              description = "Polkit agent slot-ownership metrics for node_exporter textfile";
              serviceConfig = lib.mkMerge [
                {
                  Type = "oneshot";
                  ExecStart =
                    let
                      polkitMetricsScript = pkgs.writeShellApplication {
                        name = "polkit-agent-metrics";
                        runtimeInputs = [
                          pkgs.glib
                          pkgs.systemd
                          pkgs.coreutils
                          pkgs.gawk
                          pkgs.gnugrep
                        ];
                        text = ''
                          OUT="/var/lib/prometheus-node-exporter/textfile_collectors/polkit.prom"
                          TEXTFILE_DIR="/var/lib/prometheus-node-exporter/textfile_collectors"
                          mkdir -p "$TEXTFILE_DIR"
                          # mktemp per run: fixed .tmp names collide with stale
                          # foreign-owned leftovers in this sticky 1777 dir
                          # (niri.prom 2026-09-04 live class).
                          TMP="$(mktemp "$TEXTFILE_DIR/polkit.prom.XXXXXX")"
                          chmod 644 "$TMP"
                          trap 'rm -f "$TMP"' EXIT

                          session=0
                          if systemctl --user is-active --quiet graphical-session.target; then
                            session=1
                          fi

                          errors=0
                          owned=1
                          if [ "$session" -eq 1 ]; then
                            # gdbus exits nonzero on the unowned-name error —
                            # absorb it and decide from the parsed owner, so
                            # "no owner" and "probe broke" stay separate
                            # signals (errors=1 pages on probe death; owned=0
                            # pages on the dead-agent state).
                            owner="$(gdbus call --session --dest org.freedesktop.DBus \
                              --object-path /org/freedesktop/DBus \
                              --method org.freedesktop.DBus.GetNameOwner \
                              org.freedesktop.PolicyKit1.AuthenticationAgent 2>/dev/null \
                              | grep -oE 'uint32 [0-9]+' | awk '{print $2}')" || errors=1
                            if [ "$errors" -eq 0 ] && [ -z "$owner" ]; then
                              owned=0
                            fi
                          fi

                          {
                            echo "polkit_agent_slot_owned $owned"
                            echo "polkit_agent_session_active $session"
                            echo "polkit_agent_probe_errors $errors"
                          } > "$TMP"

                          mv "$TMP" "$OUT"
                        '';
                      };
                    in
                    "${polkitMetricsScript}/bin/polkit-agent-metrics";
                }
                (harden {
                  CapabilityBoundingSet = "CAP_FOWNER CAP_DAC_OVERRIDE";
                  MemoryMax = "128M";
                  ReadWritePaths = [ "/var/lib/prometheus-node-exporter/textfile_collectors" ];
                })
              ];
            };
          };

          timers = {
            display-watchdog = {
              description = "Check for dead display every 30 seconds";
              wantedBy = [ "timers.target" ];
              timerConfig = {
                OnBootSec = "30s";
                OnUnitActiveSec = "30s";
                AccuracySec = "5s";
              };
            };

            niri-health-metrics = {
              description = "Collect niri health metrics every 30s";
              wantedBy = [ "timers.target" ];
              timerConfig = {
                OnBootSec = "30s";
                OnUnitActiveSec = "30s";
              };
            };

          user.services = {
              polkit-agent-metrics = {
                description = "Polkit agent slot-ownership metrics for node_exporter textfile";
                serviceConfig = lib.mkMerge [
                  {
                    Type = "oneshot";
                    Environment = [ "PRIMARY_USER=${config.users.primaryUser}" ];
                    ExecStart =
                      let
                        polkitMetricsScript = pkgs.writeShellApplication {
                          name = "polkit-agent-metrics";
                          runtimeInputs = [
                            pkgs.glib
                            pkgs.systemd
                            pkgs.coreutils
                            pkgs.gawk
                            pkgs.gnugrep
                          ];
                          text = ''
                            OUT="/var/lib/prometheus-node-exporter/textfile_collectors/polkit.prom"
                            TEXTFILE_DIR="/var/lib/prometheus-node-exporter/textfile_collectors"
                            # The unit is global to every user manager: only the
                            # primary user's run writes, since any other user's
                            # session-less probe would overwrite the reading with
                            # session_active 0 and slot_owned 1.
                            if [ "$(id -un)" != "$PRIMARY_USER" ]; then
                            exit 0
                            fi
                            mkdir -p "$TEXTFILE_DIR"
                            # mktemp per run: fixed .tmp names collide with stale
                            # foreign-owned leftovers in this sticky 1777 dir
                            # (niri.prom 2026-09-04 live class).
                            TMP="$(mktemp "$TEXTFILE_DIR/polkit.prom.XXXXXX")"
                            chmod 644 "$TMP"
                            trap 'rm -f "$TMP"' EXIT

                            session=0
                            if systemctl --user is-active --quiet graphical-session.target; then
                              session=1
                            fi

                            errors=0
                            owned=1
                            if [ "$session" -eq 1 ]; then
                              # gdbus exits nonzero on the unowned-name error —
                              # absorb it and decide from the parsed owner, so
                              # "no owner" and "probe broke" stay separate
                              # signals (errors=1 pages on probe death; owned=0
                              # pages on the dead-agent state).
                              owner="$(gdbus call --session --dest org.freedesktop.DBus \
                                --object-path /org/freedesktop/DBus \
                                --method org.freedesktop.DBus.GetNameOwner \
                                org.freedesktop.PolicyKit1.AuthenticationAgent 2>/dev/null \
                                | grep -oE 'uint32 [0-9]+' | awk '{print $2}')" || errors=1
                              if [ "$errors" -eq 0 ] && [ -z "$owner" ]; then
                                owned=0
                              fi
                            fi

                            {
                              echo "polkit_agent_slot_owned $owned"
                              echo "polkit_agent_session_active $session"
                              echo "polkit_agent_probe_errors $errors"
                            } > "$TMP"

                            mv "$TMP" "$OUT"
                          '';
                        };
                      in
                      "${polkitMetricsScript}/bin/polkit-agent-metrics";
                  }
                  {
                    RuntimeMaxSec = "60s";
                    MemoryMax = "128M";
                  }
                ];
              };
            };

          user.timers = {
              polkit-agent-metrics = {
                description = "Collect polkit agent slot-ownership metrics every 5m";
                wantedBy = [ "timers.target" ];
                timerConfig = {
                  OnBootSec = "2min";
                  OnUnitActiveSec = "5min";
                  AccuracySec = "30s";
                };
              };
            };
          };
          };
        };

        environment.systemPackages = [
          pkgs.xwayland-satellite
        ];
      };
    };
}
