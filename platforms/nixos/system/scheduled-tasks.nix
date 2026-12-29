# Scheduled tasks for NixOS using systemd timers
{
  pkgs,
  config,
  lib,
  ...
}@moduleArgs:
let
  inherit (config.users) primaryUser;
  # The one redaction program of the fleet (hooks/redact.sed of the
  # crush-config input): the failure toast quotes a journal line, and a
  # journal line can carry an argument that is a secret. A host without
  # the input shows no line (fail closed), says so in the journal, and
  # fails the assertion below: a rendered toast always has its mask.
  #
  # Where the inputs are read (2026-12-23, measured on both sides): the
  # module system hands a module the arguments a host provides from
  # outside (`specialArgs`, every real host's `inputs`) to an `@` binding
  # and to arguments NAMED in the head, and it does not list them in
  # `config._module.args`. A named `inputs` fails every bare test host
  # that imports this file, and a default in the head is ignored
  # (`lib/modules.nix`, `applyModuleArgs`: each named argument becomes
  # `external or _module.args.<name>`). Those test hosts pass what the
  # module needs through `_module.args`. So: the binding first, then
  # `_module.args`. Reading `_module.args` alone left the program empty
  # on evo-x2 while the VM test passed; and kaby and broadwell handed
  # their modules no inputs at all.
  flakeInputs =
    if moduleArgs ? inputs then
      moduleArgs.inputs
    else if config._module.args ? inputs then
      config._module.args.inputs
    else
      { };
  redactProgram =
    if flakeInputs ? crush-config then "${flakeInputs.crush-config}/hooks/redact.sed" else "";
  uid = builtins.toString config.users.users.${primaryUser}.uid;
  inherit (import ../../../lib/default.nix lib) harden onFailure;

  # tmp-cleanup script text — hoisted here (NOT inline in the unit) so the
  # eval-time assertion below can prove the systemd-private-* exclusion
  # survives refactors. A store-path ExecStart is invisible to cross-module
  # audits (tmp-cleaner-audit.nix); this text is the one thing eval CAN see.
  tmpCleanupText = ''
    THRESHOLD_MIN=240 # 4 hours — active builds touch files constantly

    # -x prevents crossing into bind-mounted filesystems under /tmp
    before_kb=$(du -skx /tmp 2>/dev/null | cut -f1 || true)
    before_kb=''${before_kb:-0}

    removed=0
    # Only top-level non-dotfile entries — dotfiles (.X11-unix, .font-unix,
    # lock files) are protected. Per-entry descendant check prevents
    # removing dirs that contain recently-touched files (active builds
    # writing into a dir created hours ago: dir mtime stays old but file
    # mtimes are fresh). This is MORE conservative than cleanOnBoot (which
    # wipes everything on reboot). -xdev prevents find from descending
    # into mount points on other filesystems (defense-in-depth).
    for entry in /tmp/*; do
      [ -e "$entry" ] || continue
      [ -L "$entry" ] && continue  # never follow symlinks
      [ -S "$entry" ] && continue  # skip sockets
      [ -p "$entry" ] && continue  # skip named pipes
      case "$entry" in
        # systemd-managed PrivateTmp instance dirs are live service
        # infrastructure, not stale tmp: deleting the backing dir
        # invalidates the private /tmp mount inside the unit's
        # namespace, and forgejo then failed EVERY mirror sync for
        # 12 days with "open /tmp/forgejo-clone-credentials-N: no
        # such file or directory" (2026-08-18..30). systemd's own
        # tmpfiles-clean excludes them; this script must too. The
        # mtime check below cannot protect them — an idle or
        # already-broken service writes nothing into its private
        # tmp for hours, which is exactly the stale profile this
        # script targets.
        /tmp/systemd-private-*) continue ;;
      esac
      # If ANY descendant was touched in the last THRESHOLD_MIN, the
      # entry is active — skip it.
      if find "$entry" -xdev -mmin "-$THRESHOLD_MIN" -print -quit 2>/dev/null | grep -q .; then
        continue
      fi
      # rm errors are non-fatal, but NEVER silent (2026-10-01 class: root
      # without CAP_DAC_OVERRIDE cannot unlink inside foreign-owned
      # non-writable dirs, and the old `2>/dev/null || true` suppressed
      # every EACCES — stale root/nixbld residue stood while /tmp hit
      # 100%). A failed removal now logs a WARN naming the entry, so the
      # residue class is journal-visible (StandardError=journal) instead of
      # discoverable only at ENOSPC.
      if rm -rf --one-file-system -- "$entry" 2>/dev/null; then
        removed=$((removed + 1))
      else
        echo "tmp-cleanup WARN: could not remove $entry (permission/IO — foreign-owned residue class; unit needs CAP_DAC_OVERRIDE+CAP_FOWNER, see docs/todo/services.md tmp-cleanup row)" >&2
      fi
    done

    # trash-cli parks the trash for /tmp entries ON the tmpfs (/tmp/.Trash-<uid>:
    # its same-filesystem rule), so trashing a /tmp entry frees nothing and the
    # dotfile skip above never reaches the dir. Left alone it grows for the
    # whole boot: 35 GiB at the 2026-09-17 90%-full alert, 9.0 GiB of the 38 GiB
    # that fired the 2026-12-04 one, and 88% of a freshly swept /tmp the
    # morning after. A reboot discards it identically, so it gets the same
    # grace as every other /tmp entry, judged by trash-cli's own DeletionDate
    # (the moved file keeps its old mtime). Only files/<name> and
    # info/<name>.trashinfo of a datable entry go: the trash dir, an entry
    # that cannot be dated, and a late one stay. A dot-named record gets its
    # own glob, because * skips dotfiles.
    purged=0
    now_epoch=$(date +%s)
    trash_cutoff=$((now_epoch - THRESHOLD_MIN * 60))
    for trashinfo in /tmp/.Trash-*/info/*.trashinfo /tmp/.Trash-*/info/.*.trashinfo; do
      [ -f "$trashinfo" ] && [ ! -L "$trashinfo" ] || continue
      trash_root=''${trashinfo%/info/*}
      # never resolve a user-planted link: both parents must be real dirs
      [ -L "$trash_root" ] && continue
      [ -L "$trash_root/files" ] && continue
      # An empty value must never reach date: GNU date reads an empty string
      # as midnight today (exit 0), which would date an undated entry.
      deleted_at=$(sed -n 's/^DeletionDate=//p' -- "$trashinfo" 2>/dev/null || true)
      deleted_at=''${deleted_at//[[:space:]]/}
      [ -n "$deleted_at" ] || continue
      deleted_epoch=$(date -d "$deleted_at" +%s 2>/dev/null) || deleted_epoch=0
      [ "$deleted_epoch" -gt 0 ] 2>/dev/null || continue
      [ "$deleted_epoch" -lt "$trash_cutoff" ] || continue
      trashed=''${trashinfo##*/}
      trashed=''${trashed%.trashinfo}
      if rm -rf --one-file-system -- "$trash_root/files/$trashed" "$trashinfo" 2>/dev/null; then
        purged=$((purged + 1))
      else
        echo "tmp-cleanup WARN: could not purge trash entry $trashinfo (permission/IO, foreign-owned residue class)" >&2
      fi
    done

    after_kb=$(du -skx /tmp 2>/dev/null | cut -f1 || true)
    after_kb=''${after_kb:-0}
    freed_kb=$((before_kb - after_kb))
    freed_human=$(numfmt --to=iec --suffix=B "$((freed_kb * 1024))" 2>/dev/null || echo "''${freed_kb}KB")
    echo "tmp-cleanup: removed $removed stale entries, purged $purged aged trash entries, freed $freed_human from /tmp"
  '';
in
{
  # Eval-time self-check on the hoisted text above: removing the exclusion
  # must fail `nix flake check`, not wait for the next 12-day outage
  # (2026-08-18..30: forgejo 16,318 mirror errors, discordsync 550 attachment
  # download failures, paperless celery, immich-ml — full story in
  # modules/nixos/services/tmp-cleaner-audit.nix).
  assertions = [
    {
      assertion = lib.hasInfix "systemd-private-*) continue" tmpCleanupText;
      message = ''
        tmp-cleanup guard: the systemd-private-* exclusion was removed from
        the tmp-cleanup script text (platforms/nixos/system/scheduled-tasks.nix).
        Those dirs are systemd PrivateTmp backing infrastructure: deleting one
        unlinks the bind-mount source, and every file creation inside the
        unit's private /tmp then fails ENOENT — self-perpetuating, because a
        broken service writes nothing and its dir always profiles as stale.
        Restore the case-arm exclusion (tests/test-tmp-cleanup.nix asserts the
        behavior). See docs/agents/systemd.md "NEVER let any /tmp cleaner touch
        systemd-private-*".
      '';
    }
    {
      # Every host that renders this toast has the crush-config input: the
      # cause line is masked by that input's redaction program and is
      # withheld without it, so a toast without the program says "failed"
      # and nothing else (the class of 2026-12-21 and 22). Found twice on
      # 2026-12-23: kaby and broadwell handed their modules no inputs, and
      # evo-x2's inputs were read from the wrong place.
      assertion = redactProgram != "";
      message = ''
        notify-failure@: the failure toast of this host has no redaction program.
        The toast quotes a line of the failed unit's journal and withholds it
        without the program (platforms/nixos/system/scheduled-tasks.nix).
        A host hands its modules the flake inputs that hold crush-config
        (specialArgs, as systems/evo-x2.nix does); a bare test host that
        imports the module passes them through `_module.args.inputs`.
      '';
    }
  ];

  # tmpfiles-clean CANTCREAT diagnosis (2026-10-23, task queue): the
  # 2026-10-20 15:13 run (15 min after the incident-era 14:58 boot) failed
  # status=73/CANTCREAT with NO failing line at the default log level and
  # has NOT recurred (10-21/22/23 runs all green), so a manual verbose
  # rerun today would pass and prove nothing. Instead the NEXT failure
  # captures its own evidence: OnFailure triggers a debug-level rerun of
  # the identical clean pass, and systemd-tmpfiles at debug level logs
  # every rule/path it processes - the journal then names the exact
  # un-creatable path (the ask of the original diagnosis row).
  # systemd-tmpfiles-clean is upstream-shipped (not a config.systemd.services
  # entry), so the OnFailure arms via a DROP-IN — see the
  # systemd.services.systemd-tmpfiles-clean block below for why
  # environment.etc."systemd/system/…" must NOT be used (2026-10-23: it was a
  # silent no-op, then a hard build failure).
  systemd = {
    # NOT environment.etc."systemd/system/…": /etc/systemd/system is a symlink
    # to /etc/static/systemd/system, whose systemd/system is itself a symlink
    # to the immutable system-units store path, so the etc builder cannot mkdir
    # inside it. Before that became a hard build failure it was a SILENT
    # NO-OP — verifiable on gen 939, where
    # /etc/systemd/system/systemd-tmpfiles-clean.service.d did not exist, i.e.
    # the CANTCREAT self-diagnosis this block exists for never armed.
    # overrideStrategy="asDropin" emits
    # systemd-tmpfiles-clean.service.d/overrides.conf, which systemd MERGES
    # with the packaged unit (a plain systemd.services entry would write a
    # unit file with no ExecStart, shadowing the real one).
    services.systemd-tmpfiles-clean = {
      overrideStrategy = "asDropin";
      unitConfig.OnFailure = "tmpfiles-clean-debug.service";
    };

    timers = {
      crush-update-providers = {
        description = "Daily Crush AI provider update";
        timerConfig = {
          OnCalendar = "00:00";
          Persistent = true;
          RandomizedDelaySec = "30m";
        };
        wantedBy = [ "timers.target" ];
      };

      blocklist-auto-update = {
        description = "Weekly blocklist hash update";
        timerConfig = {
          OnCalendar = "Mon *-*-* 04:00";
          Persistent = true;
          RandomizedDelaySec = "1h";
        };
        wantedBy = [ "timers.target" ];
      };

      service-health-check = {
        description = "Service health check";
        timerConfig = {
          OnCalendar = "*:0/15";
          Persistent = true;
          RandomizedDelaySec = "5m";
        };
        wantedBy = [ "timers.target" ];
      };

      rust-target-cleanup = {
        description = "Weekly Rust target/ cleanup (dirs >2GB)";
        timerConfig = {
          OnCalendar = "Sun *-*-* 05:00";
          Persistent = true;
          RandomizedDelaySec = "1h";
        };
        wantedBy = [ "timers.target" ];
      };

      stale-lsp-cleanup = {
        description = "Kill stale LSP processes (gopls, etc.) older than 5min — runs every 5min";
        timerConfig = {
          OnBootSec = "5min";
          OnUnitActiveSec = "5min";
          AccuracySec = "30s";
        };
        wantedBy = [ "timers.target" ];
      };

      disk-growth-check = {
        description = "Daily disk growth trend check — alert if /data grows >5G in 24h";
        timerConfig = {
          OnCalendar = "daily";
          Persistent = true;
          RandomizedDelaySec = "1h";
        };
        wantedBy = [ "timers.target" ];
      };

      nix-build-cleanup = {
        description = "Cleanup of orphaned Nix build sandboxes in /nix/var/nix/builds";
        timerConfig = {
          OnBootSec = "5min";
          OnUnitActiveSec = "4h";
          Persistent = true;
          RandomizedDelaySec = "5m";
        };
        wantedBy = [ "timers.target" ];
      };

      tmp-cleanup = {
        description = "Remove stale entries in /tmp older than 4 hours + aged tmpfs trash";
        timerConfig = {
          OnBootSec = "5min";
          OnUnitActiveSec = "4h";
          Persistent = true;
          RandomizedDelaySec = "5m";
        };
        wantedBy = [ "timers.target" ];
      };
    };

    services.tmpfiles-clean-debug = {
      description = "Debug-level re-run of systemd-tmpfiles --clean to name the path that made systemd-tmpfiles-clean fail (CANTCREAT diagnosis)";
      serviceConfig = {
        Type = "oneshot";
        # Boot-order correlation is the leading candidate (a tmpfiles rule
        # touching a hot-tier/DAS path in the post-incident boot sequence),
        # so the rerun must also survive a wedged path without hanging a
        # failure chain indefinitely.
        TimeoutStartSec = "10min";
        Environment = [ "SYSTEMD_LOG_LEVEL=debug" ];
        ExecStart = "${pkgs.systemd}/bin/systemd-tmpfiles --clean";
      };
    };

    services = {
      # Reusable failure notification template — use via `OnFailure = "notify-failure@%n.service"`
      "notify-failure@" = {
        description = "Notify on failure of %i";
        serviceConfig = {
          Type = "oneshot";
          User = primaryUser;
          Environment = [
            "DISPLAY=:0"
            "WAYLAND_DISPLAY=wayland-1"
            "XDG_RUNTIME_DIR=/run/user/${uid}"
          ];
          ExecStart =
            let
              notifyFailure = pkgs.writeShellApplication {
                name = "notify-failure";
                runtimeInputs = [
                  pkgs.libnotify
                  pkgs.util-linux
                  pkgs.coreutils
                  # The cause is read from the journal and masked (2026-12-23).
                  pkgs.systemd
                  pkgs.gnused
                  pkgs.gnugrep
                  pkgs.gawk
                ];
                text = ''
                  UNIT="''${1:-unknown}"
                  # The cause rides along since 2026-12-23: the toasts of
                  # 2026-12-21 and 22 said "failed" 22 times for one unit
                  # and never what the unit said. The line comes from the
                  # unit's own journal and is masked by the one redaction
                  # program of the fleet; without that program no line is
                  # shown and the journal says why.
                  REDACT_PROGRAM="${redactProgram}"

                  # failure_cause <unit>: the last line of the unit's last
                  # run in its journal that says why it stopped, masked and
                  # cut to the width of a toast (blanks squeezed, never the
                  # line's end); empty when the journal cannot be read or
                  # says nothing.
                  failure_cause() {
                    local unit="$1" line noise
                    # systemd's lines about the unit carry the unit's name
                    # and a colon in front, or nothing.
                    noise='^([A-Za-z0-9@._-]+: )?(Scheduled restart|Started |Starting |Stopped |Stopping |Finished |Failed with result|Failed to start |Triggering OnFailure|Deactivated successfully|Consumed |Skipped due to)'
                    # The last run of the unit is everything after the line
                    # in which systemd last started it, up to the line in
                    # which it notes the end of that run. What lies before
                    # is an earlier run: on the host (2026-12-23) the first
                    # exit line inside the last 60 journal lines was the
                    # previous run's, and the toast offered a line of that
                    # run. What a unit prints after its own exit line comes
                    # from its stop steps.
                    read_journal() {
                      journalctl -u "$unit" -n 200 -o cat --no-pager 2>/dev/null |
                        awk '
                          { line[NR] = $0 }
                          END {
                            start = 1
                            for (i = 1; i <= NR; i++)
                              if (line[i] ~ /(^|[A-Za-z0-9@._-]+: )(Starting |Started |Scheduled restart)/)
                                start = i
                            for (i = start; i <= NR; i++) {
                              if (line[i] ~ /(Main process exited|Control process exited|Failed with result|Failed to start )/)
                                break
                              print line[i]
                            }
                          }'
                    }
                    # The line is chosen on a lower-case copy of itself in
                    # which a fault that counts nothing is blanked first
                    # ("errors=0", "0 failed", "no warnings"): the summary
                    # line of a run is not a cause when it says nothing
                    # else (read on the host 2026-12-26: the line offered
                    # for the sync was its own "errors=0"). A line that
                    # names a fault anywhere else stays a cause, whole.
                    line="$(read_journal |
                      grep -v -E "$noise" |
                      awk '
                        {
                          t = tolower($0)
                          gsub(/(errors?|failures?|failed|warnings?|panics?|problems?)([(][a-z]+[)])?[ =:]+0([^0-9]|$)/, " ", t)
                          gsub(/(^|[^a-z0-9])0 (errors?|failures?|failed|warnings?|panics?)([^a-z]|$)/, " ", t)
                          gsub(/no (errors?|failures?|failed|warnings?|panics?)([^a-z]|$)/, " ", t)
                          if (t ~ /(^|[^a-z])(error|fatal|panic|fail(ailed|ure|s)?|cannot|unable|refused|denied|timeout|timed out|no such|not found|unreachable|deadline|invalid|warn(ing)?|abort(ed)?|enospc|no space|out of memory|gave up|forbidden|unauthorized|not permitted|killed)/)
                            print $0
                        }' |
                      tail -n 1 || true)"
                    if [ -z "$line" ]; then
                      line="$(read_journal |
                        grep -v -E "$noise" |
                        grep -v -E '^[[:space:]]*$' |
                        tail -n 1 || true)"
                    fi
                    [ -n "$line" ] || return 0
                    if [ -z "''${REDACT_PROGRAM:-}" ]; then
                      printf 'the cause of %s is withheld: this host has no redaction program\n' "$unit" |
                        logger -t "$UNIT" -p user.warning
                      return 0
                    fi
                    printf '%s\n' "$line" |
                      sed -E -f "$REDACT_PROGRAM" |
                      tr -s '[:blank:]' ' ' |
                      cut -c1-200
                  }

                  # failure_state <unit>: how the unit stands when the toast
                  # is made, in a few words: "exit 3", "signal 15", "timed
                  # out", "running" (a unit with a restart policy is back
                  # already), or nothing.
                  failure_state() {
                    local unit="$1" result status sub
                    sub="$(systemctl show "$unit" -p SubState --value 2>/dev/null || true)"
                    case "$sub" in
                    running | auto-restart)
                      printf '%s' "$sub"
                      return 0
                      ;;
                    esac
                    result="$(systemctl show "$unit" -p Result --value 2>/dev/null || true)"
                    status="$(systemctl show "$unit" -p ExecMainStatus --value 2>/dev/null || true)"
                    if [ -z "$result" ] || [ "$result" = success ]; then
                      return 0
                    fi
                    case "$result" in
                    exit-code)
                      # The main command left with 0 and the unit failed:
                      # a step before or after it failed (ExecMainStatus
                      # says nothing about those).
                      if [ "$status" = 0 ]; then
                        printf 'a step before the main command failed'
                      else
                        printf 'exit %s' "$status"
                      fi
                      ;;
                    signal)
                      printf 'signal %s' "''${status:-?}"
                      ;;
                    timeout)
                      printf 'timed out'
                      ;;
                    oom-kill)
                      printf 'killed for memory'
                      ;;
                    start-limit-hit)
                      printf 'start limit hit'
                      ;;
                    *)
                      printf '%s' "$result"
                      ;;
                    esac
                  }

                  # Rate-limit: ONE desktop notification per unit per hour —
                  # a crash-looping unit restarts every RestartUSec and must
                  # not become a popup storm (live 2026-09-29: gatus crash-
                  # loop = a critical popup every 5s for ~16h, un-silenceable
                  # because critical urgency bypasses DMS Do-Not-Disturb).
                  # Suppressed firings still land in the journal via logger.
                  STATE_DIR="''${XDG_STATE_HOME:-$HOME/.local/state}/notify-failure"
                  mkdir -p "$STATE_DIR"
                  STATE_FILE="$STATE_DIR/''${UNIT//\//_}.last"
                  NOW=$(date +%s)
                  LAST=$(stat -c %Y "$STATE_FILE" 2>/dev/null || echo 0)
                  CAUSE="$(failure_cause "$UNIT")"
                  STATE="$(failure_state "$UNIT")"
                  BODY="$UNIT"
                  if [ -n "$STATE" ]; then
                    BODY="$BODY [$STATE]"
                  fi
                  if [ -n "$CAUSE" ]; then
                    BODY="$BODY: $CAUSE"
                  fi
                  BODY="$BODY — check journalctl -u $UNIT"
                  # What the toast would say, without a toast, a state file
                  # or a rate limit: NOTIFY_FAILURE_DRY_RUN=1 prints the text
                  # for a real unit of this host.
                  if [ "''${NOTIFY_FAILURE_DRY_RUN:-}" = 1 ]; then
                    printf 'Scheduled task failed | %s\n' "$BODY"
                    exit 0
                  fi
                  if [ $(( NOW - LAST )) -ge 3600 ]; then
                    # -u normal, NEVER critical: critical urgency bypasses
                    # DMS Do-Not-Disturb, which made DND unable to silence
                    # failure storms (2026-09-29 movie-night incident).
                    # The body goes through stdin: a journal line may hold
                    # a percent sign, and the text is in the journal of
                    # this unit whether the desktop showed it or not.
                    if notify-send -u normal "Scheduled task failed" "$BODY" 2>/dev/null; then
                      printf '%s\n' "$BODY" | logger -t "$UNIT" -p user.err
                    else
                      printf 'no desktop notification was shown: %s\n' "$BODY" | logger -t "$UNIT" -p user.err
                    fi
                    touch "$STATE_FILE"
                  else
                    logger -t "$UNIT" -p user.info "Scheduled task failed — desktop notification suppressed (rate limit 1/h) — check journalctl -u $UNIT"
                  fi
                '';
              };
            in
            "${notifyFailure}/bin/notify-failure %i";
          StandardOutput = "journal";
          StandardError = "journal";
        };
      };

      # Discord path for P0 units — wire via lib onFailureP0 (= the desktop
      # toast of notify-failure@ PLUS this). The 2026-10-12 8-min
      # sole-resolver outage's ONLY signal was one rate-limited normal-
      # urgency desktop toast (DND-suppressible, and the desktop shares the
      # failure domain with the units it watches); dnsblockd / gatus /
      # signoz / clickhouse additionally page the Discord webhook the gatus
      # checks already use — DIRECTLY, not via gatus, because gatus is
      # itself P0 (its 2026-10-12 OIDC-gate death left its own checks
      # unexecuted for the whole window). The webhook arrives via the
      # dedicated sops template notify-failure-p0-env (ONLY
      # DISCORD_WEBHOOK_URL — tq-agent-pool-env doctrine: a multi-key env
      # file must not leak into a unit that fires for arbitrary failing
      # units).
      "notify-failure-p0@" = {
        description = "Notify Discord on failure of %i (P0 units)";
        serviceConfig = {
          Type = "oneshot";
          User = primaryUser;
          # Webhook env rides the dedicated sops template. Optional (empty
          # list) when sops-nix isn't loaded at all — minimal VM fixtures
          # import this platform file without it; the script then logs the
          # missing-DISCORD_WEBHOOK_URL warning and exits 0. On a real host
          # with the unit, sops.nix always renders the template (its
          # condition keys on this very unit's existence).
          EnvironmentFile = lib.optionals (
            ((config.sops or { }).templates or { }) ? "notify-failure-p0-env"
          ) [ config.sops.templates."notify-failure-p0-env".path ];
          ExecStart =
            let
              notifyFailureP0 = pkgs.writeShellApplication {
                name = "notify-failure-p0";
                runtimeInputs = [
                  pkgs.coreutils
                  pkgs.util-linux
                  pkgs.curl
                ];
                text = ''
                  UNIT="''${1:-unknown}"
                  # Rate-limit: ONE Discord post per unit per hour, same
                  # containment as the desktop toast in notify-failure@ (a
                  # crash-loop restarts every RestartUSec and must not
                  # webhook-storm). The slot is reserved BEFORE the post so a
                  # Discord-side outage cannot turn the next failure into a
                  # burst; suppressed/failed sends still land in the journal
                  # via logger.
                  STATE_DIR="''${XDG_STATE_HOME:-$HOME/.local/state}/notify-failure-p0"
                  mkdir -p "$STATE_DIR"
                  STATE_FILE="$STATE_DIR/''${UNIT//\//_}.last"
                  NOW=$(date +%s)
                  LAST=$(stat -c %Y "$STATE_FILE" 2>/dev/null || echo 0)
                  if [ $(( NOW - LAST )) -lt 3600 ]; then
                    logger -t "$UNIT" -p user.info "P0 unit failure, Discord notify suppressed (rate limit 1/h), check journalctl -u $UNIT"
                    exit 0
                  fi
                  if [ -z "''${DISCORD_WEBHOOK_URL:-}" ]; then
                    logger -t "$UNIT" -p user.err "P0 unit failure, DISCORD_WEBHOOK_URL missing (sops template notify-failure-p0-env not rendered?), check journalctl -u $UNIT"
                    exit 0
                  fi
                  touch "$STATE_FILE"
                  HOST=$(uname -n)
                  # ASCII-only script body: the writeShellApplication shellcheck
                  # stage prints the file whenever it has a finding, and its
                  # output encoder dies on non-ASCII text under the build
                  # locale (a U+2014 em dash in this body killed the build,
                  # 2026-10-20). Backticks are likewise dropped from the
                  # payload: backticks inside the single-quoted printf format
                  # trip SC2016, which is exactly what makes shellcheck print
                  # the file at all.
                  PAYLOAD=$(printf '{"content":"P0 unit FAILED on %s: %s (check journalctl -u %s; notify-failure-p0, rate limit 1/h)"}' "$HOST" "$UNIT" "$UNIT")
                  # 3 attempts x 10s cap: a failure during boot (link not yet
                  # up) still lands once the network arrives; a dead network
                  # exhausts in ~35s and logs. Best-effort by contract, a
                  # notifier must never present ITSELF as a failed unit.
                  for _ in 1 2 3; do
                    if curl -fsS --max-time 10 -H 'Content-Type: application/json' -d "$PAYLOAD" "$DISCORD_WEBHOOK_URL" >/dev/null 2>&1; then
                      logger -t "$UNIT" -p user.info "P0 unit failure, Discord notify sent, check journalctl -u $UNIT"
                      exit 0
                    fi
                    sleep 5
                  done
                  logger -t "$UNIT" -p user.err "P0 unit failure, Discord notify FAILED after 3 attempts (webhook unreachable?), check journalctl -u $UNIT"
                  exit 0
                '';
              };
            in
            "${notifyFailureP0}/bin/notify-failure-p0 %i";
          TimeoutSec = "90s";
          StandardOutput = "journal";
          StandardError = "journal";
        };
      };

      crush-update-providers = {
        description = "Update Crush AI providers";
        inherit onFailure;
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${lib.getExe' pkgs.nur.repos.charmbracelet.crush "crush"} update-providers";
          StandardOutput = "journal";
          StandardError = "journal";
        };
      };

      blocklist-auto-update = {
        description = "Download blocklists and update hashes in config";
        inherit onFailure;
        # The script is only git, nix and text tools, and a system unit gets
        # NO coreutils/gnugrep from systemd's default PATH: the 2026-11-23 run
        # died before the first hash (its `git ls-remote` was rewritten to
        # SSH by the owner's global insteadOf rule and the unit has no ssh;
        # the script now makes that lookup ignore the global git config, and
        # its grep/sed/head/mktemp calls need the packages listed here).
        path = [
          pkgs.coreutils
          pkgs.git
          pkgs.gnugrep
          pkgs.nix
          pkgs.gawk
          pkgs.gnused
        ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart =
            let
              # Intentional TREE access (nix-native plan T8.7, 2026-11-08):
              # the unit's WorkingDirectory below points into the LIVE
              # SystemNix checkout — the script commits blocklist-hash
              # updates back to the repo it reads config from. Do NOT
              # "hermeticize" by copying the tree into the closure; this
              # is the documented counter-example to the writeShellApplication
              # migration wave (the script BYTES are store-pinned via
              # readFile, the WORKING DIRECTORY is deliberately live).
              dnsUpdate = pkgs.writeShellApplication {
                name = "dns-update";
                runtimeInputs = [
                  pkgs.coreutils
                  pkgs.git
                  pkgs.gnugrep
                  pkgs.nix
                  pkgs.gawk
                  pkgs.gnused
                ];
                text = builtins.readFile ../../../scripts/dns-update.sh;
              };
            in
            "${dnsUpdate}/bin/dns-update";
          WorkingDirectory = "/home/${primaryUser}/projects/SystemNix";
          User = primaryUser;
          StandardOutput = "journal";
          StandardError = "journal";
        };
      };

      service-health-check = {
        description = "Check critical services and notify on failure";
        inherit onFailure;
        path = [
          pkgs.systemd
          pkgs.libnotify
        ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart =
            let
              criticalSystemServices = [
                "caddy"
                "dnsblockd"
                "postgresql"
              ];
              # Intentionally-gated critical services: down + gate marker
              # absent = EXPECTED (report-only, never fails the unit — the
              # 2026-09-09 chronic-FAIL doctrine applied 2026-10-08 with the
              # owner's "forgejo is not ready yet" confirmation: forgejo stays
              # subvol-gated until the migration finalizes, and a per-tick
              # FAIL keeps service-health-check failed + opens deploy exit-4
              # windows for a KNOWN state). Marker present + down = real
              # failure. Marker mirrors forgejo.nix's subvolMigratedMarker
              # (ConditionPathExists semantics: unit runs only once it
              # exists). "or" chain covers a missing forgejo module.
              gatedSystemServices = [
                {
                  name = "forgejo";
                  marker = "${config.services.forgejo.stateDir or "/var/lib/forgejo"}/.subvol-migrated";
                }
              ];
              ignoredFailedServices = [
                "session-*"
                "user@*"
                # The checker's own failed state is the previous run's report
                # (exit 1 while something is down), not a service down.
                "service-health-check.service"
              ];
              # `|| true`: writeShellApplication runs with errexit — a bare
              # failing check_service kills the script before the FAILED
              # report or notify-send ever runs (2026-10-08: the checker died
              # silently at the gated-down forgejo, 6s of retries then exit 1
              # with zero output, because of exactly this). Failures must
              # accumulate in FAILED and reach the report.
              checkBlock = svc: "check_service ${svc} || true";
              gatedBlock = { name, marker }: "check_gated_service ${name} ${marker} || true";
              ignorePattern = builtins.concatStringsSep " | " ignoredFailedServices;
              healthCheck = pkgs.writeShellApplication {
                name = "service-health-check";
                runtimeInputs = [
                  pkgs.systemd
                  pkgs.libnotify
                  pkgs.coreutils
                  pkgs.gnugrep
                  pkgs.gawk
                ];
                text = ''
                  export DISPLAY=:0
                  export WAYLAND_DISPLAY=wayland-1
                  XDG_RUNTIME_DIR=/run/user/$(id -u)
                  export XDG_RUNTIME_DIR

                  STATE_DIR="$HOME/.cache/service-health-check"
                  # Episode ledger: one file per unit that failed, named "<scope>:<unit>",
                  # holding "<strikes> <failure epoch> <recovered epoch or -> <notified or ->".
                  LEDGER_DIR="$STATE_DIR/failures"
                  # A first failure older than this is FAILED without a second run: nothing
                  # retried it for a day, so its retry is not what the next hours bring.
                  ACUTE_MAX_AGE_SECONDS=86400
                  # An episode stays open until the unit has been clean for this long. A unit
                  # that fails again inside the window belongs to the episode already
                  # notified and does not pop up a second time.
                  EPISODE_GRACE_SECONDS=21600
                  mkdir -p "$LEDGER_DIR"
                  # The set hash the previous checker version kept; the ledger replaces it.
                  rm -f "$STATE_DIR/last-notified-failed"

                  # Member lines of the report, "\n"-joined. A unit whose episode was not
                  # notified yet is news and comes first; one already notified is still failed.
                  NEW_MEMBERS=""
                  KNOWN_MEMBERS=""
                  # Space-delimited unit ids already in FAILED (exact-token membership test).
                  FAILED_UNITS=""
                  # Space-delimited "<scope>:<unit>" keys in FAILED, the units the report
                  # decides about.
                  FAILED_KEYS=""
                  PENDING=""
                  # Space-delimited "<scope>:<unit>" keys examined this run; a ledger file
                  # whose key is absent here belongs to a unit that is no longer failed.
                  OBSERVED=""
                  GATED=""
                  TOTAL=0
                  NOW_EPOCH="$(date +%s)"

                  # fail <ledger key> <member line>: the unit is FAILED. Its ledger entry
                  # says whether this episode was already notified.
                  fail() {
                      record_load "$1"
                      if [ "$r_notified" = y ]; then
                          KNOWN_MEMBERS="$KNOWN_MEMBERS\n$2"
                      else
                          NEW_MEMBERS="$NEW_MEMBERS\n$2"
                      fi
                  }

                  pend() {
                      PENDING="$PENDING\n  $1"
                  }

                  # "$1" is the manager that owns the unit: "system" or "user".
                  unit_prop() {
                      if [ "$1" = "user" ]; then
                          systemctl --user show "$2" -p "$3" --value 2>/dev/null || true
                      else
                          systemctl show "$2" -p "$3" --value 2>/dev/null || true
                      fi
                  }

                  unit_active() {
                      if [ "$1" = "user" ]; then
                          systemctl --user is-active --quiet "$2" 2>/dev/null
                      else
                          systemctl is-active --quiet "$2" 2>/dev/null
                      fi
                  }

                  # One unit id per line, of every failed service of the given manager.
                  list_failed() {
                      if [ "$1" = "user" ]; then
                          systemctl --user --failed --no-legend --no-pager --plain --type=service 2>/dev/null | awk '{print $1}'
                      else
                          systemctl --failed --no-legend --no-pager --plain --type=service 2>/dev/null | awk '{print $1}'
                      fi
                  }

                  # A ledger write that fails costs one check cycle of classification (the
                  # next run starts from the stale file), never the report.
                  ledger_write() {
                      if printf '%s\n' "$2" > "$1.tmp" && mv -f "$1.tmp" "$1"; then
                          return 0
                      fi
                      echo "WARN: could not update the episode ledger for $1" >&2
                  }

                  # record_load <key>: the ledger entry of one unit in r_strikes, r_epoch,
                  # r_recovered and r_notified. A missing or damaged entry reads as a new
                  # episode: no strikes, never recovered, never notified.
                  record_load() {
                      local file="$LEDGER_DIR/$1"
                      r_strikes=0
                      r_epoch="-"
                      r_recovered="-"
                      r_notified="-"
                      [ -f "$file" ] || return 0
                      read -r r_strikes r_epoch r_recovered r_notified < "$file" || true
                      case "$r_strikes" in
                          "" | *[!0-9]*)
                              r_strikes=0
                              r_epoch="-"
                              r_recovered="-"
                              r_notified="-"
                              ;;
                      esac
                      case "$r_epoch" in
                          "" | *[!0-9]*) r_epoch="-" ;;
                      esac
                      case "$r_recovered" in
                          "" | *[!0-9]*) r_recovered="-" ;;
                      esac
                      if [ "$r_notified" != "y" ]; then
                          r_notified="-"
                      fi
                  }

                  record_save() {
                      ledger_write "$LEDGER_DIR/$1" "$r_strikes $r_epoch $r_recovered $r_notified"
                  }

                  # record_bump <key> <failure epoch or ->: one more strike for a failure
                  # not seen before, and the unit is failing again, so it is not recovering.
                  record_bump() {
                      if [ "$2" != "$r_epoch" ]; then
                          r_strikes=$((r_strikes + 1))
                          r_epoch="$2"
                      fi
                      r_recovered="-"; record_save "$1"
                  }

                  check_service() {
                      TOTAL=$((TOTAL + 1))
                      # Retry up to 3 times with 2s pauses: services may be restarting during
                      # a deploy (activating/reloading state).
                      for _attempt in 1 2 3; do
                          if systemctl is-active --quiet "$1" 2>/dev/null; then
                              return 0
                          fi
                          sleep 2
                      done
                      FAILED_UNITS="$FAILED_UNITS $1.service"
                      FAILED_KEYS="$FAILED_KEYS system:$1.service"
                      OBSERVED="$OBSERVED system:$1.service"
                      fail "system:$1.service" "$1.service"
                      return 1
                  }

                  # Gated critical service: down + condition marker absent = expected-by-design
                  # (report in GATED, never fail); marker present + down = genuine regression
                  # (fail like any other).
                  check_gated_service() {
                      TOTAL=$((TOTAL + 1))
                      if systemctl is-active --quiet "$1" 2>/dev/null; then
                          return 0
                      fi
                      if [ ! -e "$2" ]; then
                          GATED="$GATED\n  $1 (gated: $2 absent)"
                          return 0
                      fi
                      FAILED_UNITS="$FAILED_UNITS $1.service"
                      FAILED_KEYS="$FAILED_KEYS system:$1.service"
                      OBSERVED="$OBSERVED system:$1.service"
                      fail "system:$1.service" "$1.service"
                      return 1
                  }

                  # systemd's failed state is a latch, not a severity: a oneshot that exited
                  # non-zero once looks exactly like one that has failed for weeks, and the
                  # latch holds until a run succeeds. What separates the two is whether
                  # anything retries the unit on its own.
                  #   - No trigger (a daemon, an activation-only oneshot) or no trigger that
                  #     is active: nothing retries it, so it is FAILED at once.
                  #   - An active trigger (timer, path): the FIRST failure is acute, reported
                  #     as PENDING in the journal only. The unit's own OnFailure hook already
                  #     alerted for it and its next run may heal it. Found failed again after
                  #     the trigger re-fired, the retry did not help: FAILED, until a run
                  #     succeeds.
                  # systemd keeps no failure count, and its timestamps cannot rebuild one:
                  # after a retry both LastTriggerUSec and InactiveEnterTimestamp belong to
                  # the newest run, and a sub-second run shares the trigger's second. So the
                  # count lives in the ledger: a failure epoch not seen before is one more
                  # strike.
                  classify_failure() {
                      local scope="$1" unit="$2" label="$3"
                      local key trigger failed_at parsed failed_epoch retry_owed trigger_unit
                      key="$scope:$unit"
                      OBSERVED="$OBSERVED $key"
                      FAILED_UNITS="$FAILED_UNITS $unit"
                      trigger="$(unit_prop "$scope" "$unit" TriggeredBy)" || true
                      retry_owed=false
                      while IFS= read -r trigger_unit; do
                          # TriggeredBy is a space-separated list: any active trigger owes
                          # a retry.
                          if [ -n "$trigger_unit" ] && unit_active "$scope" "$trigger_unit"; then
                              retry_owed=true
                              break
                          fi
                      done <<< "$(printf '%s' "$trigger" | tr ' ' '\n')"
                      failed_at="$(unit_prop "$scope" "$unit" InactiveEnterTimestamp)" || true
                      # An empty timestamp parses as midnight today, which is a plausible
                      # lie: fail closed instead. Epoch 0 stands for an unknown failure time:
                      # older than any age cap, it is FAILED at once.
                      failed_epoch=0
                      if [ -n "$failed_at" ]; then
                          parsed="$(date -d "$failed_at" +%s 2>/dev/null)" || parsed=""
                          if [ -n "$parsed" ]; then
                              failed_epoch="$parsed"
                          fi
                      fi
                      record_load "$key"
                      if [ "$retry_owed" = false ]; then
                          record_bump "$key" "$failed_epoch"
                          FAILED_KEYS="$FAILED_KEYS $key"
                          fail "$key" "$unit ($label)"
                          return 0
                      fi
                      record_bump "$key" "$failed_epoch"
                      if [ "$r_strikes" -eq 1 ] && [ "$NOW_EPOCH" -lt $((failed_epoch + ACUTE_MAX_AGE_SECONDS)) ]; then
                          pend "$unit ($label, timer retry pending)"
                      else
                          FAILED_KEYS="$FAILED_KEYS $key"
                          fail "$key" "$unit ($label)"
                      fi
                  }

                  # Every failed service of one manager that no check above already covered.
                  # Transient units (systemd-run: tests, soaks, one-off probes) belong to
                  # whoever ran them, not to the declared system, and never run again: a
                  # failed one is debris for its creator to reset, not a service down.
                  sweep_failed() {
                      local scope="$1" label="$2" unit
                      while IFS= read -r unit; do
                          [ -n "$unit" ] || continue
                          case "$unit" in
                              ${ignorePattern})
                                  ;;
                              *)
                                  case " $FAILED_UNITS " in
                                      *" $unit "*) ;;
                                      *)
                                          if [ "$(unit_prop "$scope" "$unit" Transient)" != "yes" ]; then
                                              classify_failure "$scope" "$unit" "$label"
                                          fi
                                          ;;
                                  esac
                                  ;;
                          esac
                      done < <(list_failed "$scope")
                  }

                  # === Critical system services: must be running ===
                  ${builtins.concatStringsSep "\n" (map checkBlock criticalSystemServices)}

                  # === Gated critical services: down is expected while the gate holds ===
                  ${builtins.concatStringsSep "\n" (map gatedBlock gatedSystemServices)}

                  # === Dynamic: every other failed system service ===
                  sweep_failed system "failed"

                  # === Dynamic: every failed user service ===
                  sweep_failed user "user, failed"

                  # A ledger entry whose unit is no longer failed had a successful run: the
                  # streak count starts over. The episode itself stays open until the unit
                  # has been clean for the grace period, because a unit that fails again
                  # inside it is the episode already notified.
                  for ledger in "$LEDGER_DIR"/*; do
                      [ -e "$ledger" ] || continue
                      case " $OBSERVED " in
                          *" $(basename "$ledger") "*)
                              ;;
                          *)
                              record_load "$(basename "$ledger")"
                              if [ "$r_recovered" = "-" ]; then
                                  r_strikes=0
                                  r_recovered="$NOW_EPOCH"
                                  record_save "$(basename "$ledger")"
                                  if [ "$r_notified" = "y" ]; then
                                      echo "RECOVERED: $(basename "$ledger") is no longer failed (notified in this episode)"
                                  fi
                              elif [ "$NOW_EPOCH" -ge $((r_recovered + EPISODE_GRACE_SECONDS)) ]; then
                                  rm -f "$ledger" || true
                                  echo "EPISODE CLOSED: $(basename "$ledger") stayed clean for $((EPISODE_GRACE_SECONDS / 3600))h"
                              fi
                              ;;
                      esac
                  done

                  # Each space-delimited key of a list on its own line.
                  each_key() {
                      printf '%s' "$1" | tr ' ' '\n'
                  }

                  # Each member of a "\n"-joined list on its own line, indented two spaces.
                  indented() {
                      while IFS= read -r member; do
                          [ -n "$member" ] || continue
                          echo "  $member"
                      done <<< "$(printf '%b' "$1")"
                  }

                  # === Report ===
                  # Desktop notification, once per failed unit per episode (owner directive
                  # 2026-11-24: never the same "Health Check: services down" notification
                  # stacked). The unit's ledger entry says whether this episode was already
                  # notified; a member that merely recovers is journal-only (good news is not
                  # a critical popup), and a member that re-fails inside the grace period is
                  # the same episode. The unit still exits 1 on every failing tick (journal +
                  # OnFailure + deploy exit-4 semantics unchanged).
                  FAILED="$NEW_MEMBERS$KNOWN_MEMBERS"
                  unnotified=""
                  while IFS= read -r key; do
                      [ -n "$key" ] || continue
                      record_load "$key"
                      if [ "$r_notified" != "y" ]; then
                          unnotified="$unnotified $key"
                      fi
                  done <<< "$(each_key "$FAILED_KEYS")"
                  if [ -n "$FAILED" ]; then
                      if [ -n "$unnotified" ]; then
                          body="$(indented "$NEW_MEMBERS")"
                          if [ -n "$KNOWN_MEMBERS" ]; then
                              body="$body
                    already notified, still failed:
                  $(indented "$KNOWN_MEMBERS")"
                          fi
                          notify-send -u critical "Health Check: services down" "$body" 2>/dev/null || true
                          echo "NOTIFIED: failed unit(s) not notified in their episode:$unnotified"
                      else
                          echo "NOTIFY-SKIPPED: every failed unit was already notified in its episode (desktop dedup)"
                      fi
                      while IFS= read -r key; do
                          [ -n "$key" ] || continue
                          record_load "$key"
                          r_notified="y"
                          r_recovered="-"
                          record_save "$key"
                      done <<< "$(each_key "$FAILED_KEYS")"
                      echo "FAILED:$(indented "$FAILED")"
                  else
                      if [ -n "$PENDING" ]; then
                          echo "OK: $TOTAL/$TOTAL critical services active, no chronic failure (first failures below are pending their retry)"
                      else
                          echo "OK: $TOTAL/$TOTAL critical services active, no failed services"
                      fi
                  fi
                  open_episodes=0
                  for ledger in "$LEDGER_DIR"/*; do
                      [ -e "$ledger" ] || continue
                      open_episodes=$((open_episodes + 1))
                  done
                  if [ -n "$PENDING" ]; then
                      echo -e "PENDING (first failure, retry owed on its trigger, its own OnFailure hook alerted):$PENDING"
                  fi
                  if [ -n "$GATED" ]; then
                      echo -e "GATED (expected down):$GATED"
                  fi
                  if [ "$open_episodes" -gt 0 ] && [ -z "$FAILED" ]; then
                      echo "OPEN EPISODES: $open_episodes unit(s) failed within the last $((EPISODE_GRACE_SECONDS / 3600))h and are clean now (a re-failure inside that window is not notified again)"
                  fi
                  if [ -n "$FAILED" ]; then
                      exit 1
                  fi
                  exit 0
                '';
              };
            in
            "${healthCheck}/bin/service-health-check";
          User = primaryUser;
          Environment = [
            "DISPLAY=:0"
            "WAYLAND_DISPLAY=wayland-1"
            "XDG_RUNTIME_DIR=/run/user/${uid}"
          ];
          StandardOutput = "journal";
          StandardError = "journal";
        };
      };

      rust-target-cleanup = {
        description = "Weekly Rust target/ cleanup (dirs >2GB)";
        inherit onFailure;
        serviceConfig =
          harden {
            MemoryMax = "256M";
            ProtectHome = "read-only";
            ReadWritePaths = [ "/home/${primaryUser}/projects" ];
          }
          // {
            Type = "oneshot";
            User = primaryUser;
            Environment = [
              "DISPLAY=:0"
              "WAYLAND_DISPLAY=wayland-1"
              "XDG_RUNTIME_DIR=/run/user/${uid}"
            ];
            ExecStart =
              let
                rustCleanup = pkgs.writeShellApplication {
                  name = "rust-target-cleanup";
                  runtimeInputs = [
                    # cargo-sweep was removed from nixpkgs (abandoned upstream);
                    # cargo-clean-all is its declared replacement and skips
                    # projects compiled within --keep-days.
                    pkgs.cargo-clean-all
                    pkgs.findutils
                    pkgs.coreutils
                    pkgs.libnotify
                  ];
                  text = ''
                    SIZE_THRESHOLD_KB=$((2 * 1024 * 1024))
                    SEARCH_ROOTS=("/home/${primaryUser}/projects")
                    TOTAL_FREED_KB=0
                    CLEANED=0
                    SKIPPED=0
                    FAILED=0

                    log() { echo "[rust-target-cleanup] $*"; }

                    for root in "''${SEARCH_ROOTS[@]}"; do
                      [ -d "$root" ] || continue

                      while IFS= read -r target_dir; do
                        [ -d "$target_dir" ] || continue
                        dir_size_kb=$(du -sk "$target_dir" 2>/dev/null | cut -f1) || true || true

                        if [ -z "$dir_size_kb" ] || [ "$dir_size_kb" -lt "$SIZE_THRESHOLD_KB" ]; then
                          SKIPPED=$((SKIPPED + 1))
                          continue
                        fi

                        dir_size_human=$(numfmt --to=iec --suffix=B "$((dir_size_kb * 1024))")
                        project=$(dirname "$target_dir")

                        if [ -f "$project/Cargo.toml" ]; then
                          log "cargo-clean-all --keep-days 7 in $project ($dir_size_human)"
                          if cargo-clean-all --yes --keep-days 7 "$project"; then
                            new_size_kb=$(du -sk "$target_dir" 2>/dev/null | cut -f1 || true)
                            new_size_kb=''${new_size_kb:-0}
                            freed_kb=$((dir_size_kb - new_size_kb))
                            TOTAL_FREED_KB=$((TOTAL_FREED_KB + freed_kb))
                            CLEANED=$((CLEANED + 1))
                            freed_human=$(numfmt --to=iec --suffix=B "$((freed_kb * 1024))")
                            log "Cleaned $project — freed $freed_human"
                          else
                            log "cargo-clean-all failed for $project, falling back to full removal"
                            rm -rf "$target_dir"
                            TOTAL_FREED_KB=$((TOTAL_FREED_KB + dir_size_kb))
                            CLEANED=$((CLEANED + 1))
                            log "Fallback removed $target_dir — freed $dir_size_human"
                          fi
                        else
                          log "Removing orphaned target/ $target_dir ($dir_size_human)"
                          if rm -rf "$target_dir"; then
                            TOTAL_FREED_KB=$((TOTAL_FREED_KB + dir_size_kb))
                            CLEANED=$((CLEANED + 1))
                            log "Removed orphan $target_dir — freed $dir_size_human"
                          else
                            FAILED=$((FAILED + 1))
                            log "FAILED to remove $target_dir"
                          fi
                        fi
                      done < <(find "$root" \
                        -type d \
                        -name target \
                        -not -path '*/.*')
                    done

                    TOTAL_FREED_HUMAN=$(numfmt --to=iec --suffix=B "$((TOTAL_FREED_KB * 1024))")
                    log "Done: cleaned $CLEANED, skipped $SKIPPED (under 2GB), failed $FAILED, freed $TOTAL_FREED_HUMAN"

                    if [ "$CLEANED" -gt 0 ]; then
                      notify-send -u low \
                        "Rust target/ cleanup" \
                        "Cleaned $CLEANED projects, freed $TOTAL_FREED_HUMAN" 2>/dev/null || true
                    fi
                  '';
                };
              in
              "${rustCleanup}/bin/rust-target-cleanup";
            StandardOutput = "journal";
            StandardError = "journal";
          };
      };

      stale-lsp-cleanup = {
        description = "Kill stale LSP processes (gopls, etc.) running longer than 5min";
        inherit onFailure;
        serviceConfig =
          harden {
            MemoryMax = "128M";
            ProtectHome = "read-only";
          }
          // {
            Type = "oneshot";
            User = primaryUser;
            ExecStart =
              let
                lspCleanup = pkgs.writeShellApplication {
                  name = "stale-lsp-cleanup";
                  runtimeInputs = [
                    pkgs.procps
                    pkgs.coreutils
                  ];
                  text = ''
                    MAX_AGE_SECONDS=$((5 * 60))
                    LSP_PROCESS_NAMES=("gopls" "typescript-language-server" "vtsls" "rust-analyzer" "lua-language-server")
                    KILLED=0

                    for proc_name in "''${LSP_PROCESS_NAMES[@]}"; do
                      while IFS= read -r pid; do
                        [ -z "$pid" ] && continue
                        elapsed=$(ps -o etimes= -p "$pid" 2>/dev/null | tr -d ' ') || true || true
                        [ -z "$elapsed" ] && continue
                        if [ "$elapsed" -gt "$MAX_AGE_SECONDS" ]; then
                          elapsed_m=$((elapsed / 60))
                          elapsed_s=$((elapsed % 60))
                          echo "Killing stale $proc_name (PID $pid, running ''${elapsed_m}m''${elapsed_s}s)"
                          kill "$pid" 2>/dev/null || true
                          KILLED=$((KILLED + 1))
                        fi
                      done < <(pgrep -u "$USER" "$proc_name" 2>/dev/null)
                    done

                    echo "Done: killed $KILLED stale LSP processes"
                  '';
                };
              in
              "${lspCleanup}/bin/stale-lsp-cleanup";
            StandardOutput = "journal";
            StandardError = "journal";
          };
      };

      nix-build-cleanup = {
        description = "Remove orphaned Nix build sandboxes (builder PID dead, no writes >1h)";
        inherit onFailure;
        serviceConfig =
          harden {
            # Build sandboxes are nixbld-owned (0700 dirs + read-only Go modcache
            # trees) — rm needs DAC override or every run dies EACCES (2026-09-06).
            CapabilityBoundingSet = "CAP_DAC_OVERRIDE";
            MemoryMax = "128M";
            ProtectHome = true;
            ReadWritePaths = [ "/nix/var/nix/builds" ];
          }
          // {
            Type = "oneshot";
            ExecStart =
              let
                buildCleanup = pkgs.writeShellApplication {
                  name = "nix-build-cleanup";
                  runtimeInputs = [
                    pkgs.findutils
                    pkgs.coreutils
                  ];
                  text = ''
                    BUILD_DIR="/nix/var/nix/builds"
                    [ -d "$BUILD_DIR" ] || exit 0

                    before_kb=$(du -sk "$BUILD_DIR" 2>/dev/null | cut -f1 || true)
                    before_kb=''${before_kb:-0}

                    # A sandbox is orphaned ONLY if its embedded daemon-builder PID
                    # is gone AND nothing in its tree was written in the last hour.
                    # The old top-level `-mmin +60` check murdered LIVE builds: the
                    # top dir's mtime freezes at creation while builds churn deep
                    # inside, so every >1h build (clickhouse: 2-4h at -j8) was
                    # rm -rf'd mid-build by this very service (2026-10-03: three
                    # builds killed at 03:20/07:24/11:25; nix then died with
                    # "opening directory"/"setting permissions" ENOENT races).
                    candidates=$(find "$BUILD_DIR" -maxdepth 1 -type d -name 'nix-*' -mmin +60 2>/dev/null || true)
                    for dir in $candidates; do
                      name=$(basename "$dir")
                      pid=''${name#nix-}
                      pid=''${pid%%-*}
                      if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
                        # Builder still alive = active build. Pid-recycle edge
                        # cases only ever DELAY cleanup, never kill a build.
                        echo "Skipping $name: builder PID $pid alive"
                        continue
                      fi
                      if [ -n "$(find "$dir" -mmin -60 -print -quit 2>/dev/null)" ]; then
                        echo "Skipping $name: writes within the last hour"
                        continue
                      fi
                      rm -rf "$dir"
                    done

                    after_kb=$(du -sk "$BUILD_DIR" 2>/dev/null | cut -f1 || true)
                    after_kb=''${after_kb:-0}
                    freed_kb=$((before_kb - after_kb))
                    freed_human=$(numfmt --to=iec --suffix=B "$((freed_kb * 1024))" 2>/dev/null || echo "''${freed_kb}KB")

                    orphan_count=$(find "$BUILD_DIR" -maxdepth 1 -type d -name 'nix-*' 2>/dev/null | wc -l)
                    echo "Cleaned orphaned build sandboxes — freed $freed_human, $orphan_count remaining"
                  '';
                };
              in
              "${buildCleanup}/bin/nix-build-cleanup";
            StandardOutput = "journal";
            StandardError = "journal";
          };
      };

      tmp-cleanup = {
        description = "Remove stale top-level entries in /tmp untouched for >4h + the on-tmpfs trash";
        inherit onFailure;
        serviceConfig = lib.mkMerge [
          (harden {
            MemoryMax = "128M";
            ProtectHome = true;
            PrivateTmp = false; # MUST see the real /tmp, not a private tmpfs
            ReadWritePaths = [ "/tmp" ];
            # Root WITHOUT capabilities cannot unlink inside foreign-owned
            # non-writable dirs (DAC checks apply to uid 0 too once
            # CAP_DAC_OVERRIDE is dropped) — the unit's whole job is deleting
            # stale nixbld/root build residue, so it carries the two unlink
            # capabilities (bun-memory-watchdog precedent). harden{}'s
            # mkDefault' empty bounding set loses to this direct key.
            CapabilityBoundingSet = "CAP_DAC_OVERRIDE CAP_FOWNER";
          })
          {
            Type = "oneshot";
            ExecStart =
              let
                tmpCleanup = pkgs.writeShellApplication {
                  name = "tmp-cleanup";
                  runtimeInputs = [
                    pkgs.findutils
                    pkgs.coreutils
                  ];
                  text = tmpCleanupText;
                };
              in
              "${tmpCleanup}/bin/tmp-cleanup";
            StandardOutput = "journal";
            StandardError = "journal";
          }
        ];
      };

      disk-growth-check = {
        description = "Check /data disk growth trend and alert if >5G/day";
        inherit onFailure;
        # StateDirectory, NOT ReadWritePaths + preStart mkdir: systemd builds
        # the mount namespace BEFORE any ExecStartPre, so a ReadWritePaths
        # entry pointing at a missing dir aborts with status=226/NAMESPACE
        # and the in-unit mkdir can never create its own namespace path
        # (live bug: unit failed 226 on every run while /var/lib/disk-growth
        # was absent, blinding the /data growth alert for days). PID 1
        # creates StateDirectory dirs before namespace assembly.
        serviceConfig =
          harden {
            MemoryMax = "128M";
            ProtectHome = "read-only";
            StateDirectory = "disk-growth";
          }
          // {
            Type = "oneshot";
            ExecStart =
              let
                diskGrowth = pkgs.writeShellApplication {
                  name = "disk-growth-check";
                  runtimeInputs = [
                    pkgs.coreutils
                    pkgs.util-linux
                  ];
                  text = ''
                    STATE_DIR="/var/lib/disk-growth"
                    STATE_FILE="$STATE_DIR/last_usage_bytes"
                    THRESHOLD=$((5 * 1024 * 1024 * 1024))
                    MOUNT_POINT="/data"

                    # errexit+pipefail: `|| true` rescues a df failure so the
                    # empty-capture guard below stays REACHABLE and exits 1
                    # (absent /data is an alert, not a unit crash)
                    current_bytes=$(df --output=used --block-size=1 "$MOUNT_POINT" 2>/dev/null | tail -1 | tr -d ' ') || true

                    if [ -z "$current_bytes" ]; then
                      echo "ERROR: could not read disk usage for $MOUNT_POINT"
                      exit 1
                    fi

                    current_human=$(numfmt --to=iec --suffix=B "$current_bytes")
                    echo "Current /data usage: $current_human"

                    if [ -f "$STATE_FILE" ]; then
                      last_bytes=$(cat "$STATE_FILE")
                      delta=$((current_bytes - last_bytes))
                      # `--` is load-bearing: a SHRINKING delta is negative
                      # and numfmt parses a leading-dash arg as an unknown
                      # option — under errexit that exits 1 and fails the
                      # unit (found live by the guard-scripts VM test)
                      delta_human=$(numfmt --to=iec --suffix=B -- "$delta")

                      if [ "$delta" -gt "$THRESHOLD" ]; then
                        echo "WARNING: /data grew $delta_human in 24h (threshold: 5G)"
                        # The baseline advances on every run, this one too: an
                        # exit before the write froze it on 2026-11-16, and
                        # every later night reported the same 12-day delta as
                        # "in 24h".
                        printf '%s' "$current_bytes" > "$STATE_FILE"
                        exit 1
                      else
                        echo "Growth: $delta_human in 24h (under 5G threshold)"
                      fi
                    else
                      echo "No previous measurement — recording baseline"
                    fi

                    mkdir -p "$STATE_DIR"
                    printf '%s' "$current_bytes" > "$STATE_FILE"
                  '';
                };
              in
              "${diskGrowth}/bin/disk-growth-check";
            StandardOutput = "journal";
            StandardError = "journal";
          };
      };
    };
  };
}
