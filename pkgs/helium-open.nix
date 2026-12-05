{
  writeShellApplication,
  coreutils,
  gnugrep,
  systemd,
  util-linux,
  # One launch takes 0.3-3 s on an idle machine and longer under load.
  # Chromium's own client gives a silent owner 20 s before it kills that
  # owner and takes the profile over as a browser outside helium.service,
  # so this ceiling has to sit between the two. At 5 s it expired on
  # healthy instances and restarted the browser on every second open
  # (journal + shell history, 2026-11-29 to 2026-12-05).
  delegateCeilingSeconds ? 15,
  startWaitSeconds ? 30,
  replaceWaitSeconds ? 45,
}:
writeShellApplication {
  name = "helium-open";
  runtimeInputs = [
    coreutils
    gnugrep
    systemd
    util-linux
  ];
  text = ''
    profile_dir="''${HELIUM_PROFILE_DIR:-$HOME/.config/net.imput.helium}"
    delegate_ceiling="${toString delegateCeilingSeconds}"
    start_wait="${toString startWaitSeconds}"
    replace_wait="${toString replaceWaitSeconds}"

    launcher_log=
    launcher_log="$(mktemp)"
    trap 'rm -f "$launcher_log"' EXIT

    # Live main-profile owner pid from Chromium's own singleton lock —
    # the same primitive the browser trusts (NOT an argv pgrep). Empty
    # output = no healthy owner.
    singleton_owner() {
      local target host pid
      if ! target=$(readlink "$profile_dir/SingletonLock" 2>/dev/null); then
        return 1
      fi
      host="''${target%-*}"
      pid="''${target##*-}"
      if [ "$host" != "$(uname -n)" ]; then
        return 1
      fi
      case "$pid" in
        "" | *[!0-9]*) return 1 ;;
      esac
      if ! grep -aq "ozone-platform-hint" "/proc/$pid/cmdline" 2>/dev/null; then
        return 1
      fi
      if grep -aq "user-data-dir" "/proc/$pid/cmdline" 2>/dev/null; then
        return 1
      fi
      printf '%s\n' "$pid"
    }

    wait_owner() {
      local waited=0 limit="''${1:-30}"
      while [ "$waited" -lt "$limit" ]; do
        if [ -n "$(singleton_owner)" ]; then
          return 0
        fi
        sleep 1
        waited=$((waited+1))
      done
      return 1
    }

    # Delegate to the live instance via the singleton. The launcher's own
    # output is held back: a healthy launch only produces teardown noise
    # (zygote "Broken pipe"), a failed one is quoted in the report.
    delegate() {
      local rc=0
      timeout --kill-after=3 "$delegate_ceiling" env -u QT_STYLE_OVERRIDE helium "$@" >"$launcher_log" 2>&1 || rc=$?
      return "$rc"
    }

    # Goes to the caller's stderr AND the journal (tag helium-open): the
    # callers that matter (`open`, the desktop entry) discard stderr.
    report() {
      local detail
      detail="$(tail -n 3 "$launcher_log" 2>/dev/null | tr '\n' ' ')"
      echo "helium-open: $1" >&2
      logger -t helium-open -- "$1 Launcher output: ''${detail:-none}" || true
    }

    if [ -z "$(singleton_owner)" ]; then
      # No live owner: the SERVICE is the only thing that may start one.
      systemctl --user start helium.service || true
      if ! wait_owner "$start_wait"; then
        report "helium.service started no browser within ''${start_wait}s. Check: journalctl --user -u helium.service -n 30"
        exit 1
      fi
    fi

    if delegate "$@"; then
      exit 0
    fi

    # Singleton wedged or stale: converge = kill-and-replace through
    # systemd, then delegate once more into the fresh instance. Without
    # this step a hung launcher would take the profile over itself at
    # Chromium's own 20 s mark.
    report "browser did not acknowledge within ''${delegate_ceiling}s. Replacing it through helium.service"
    systemctl --user restart helium.service || true
    if wait_owner "$replace_wait" && delegate "$@"; then
      exit 0
    fi

    report "singleton unreachable even after helium.service restart. Check: journalctl --user -u helium.service -n 30"
    exit 1
  '';
}
