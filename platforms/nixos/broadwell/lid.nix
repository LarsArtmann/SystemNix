# The lid of the Latitude (broadwell): closing it changes nothing for the
# machine, and only the panel goes dark.
#
# Used like a server (owner, 2026-12-15): a closed lid must not suspend, on AC
# or on battery, and booting with the lid closed must not light a panel nobody
# looks at. logind ignores the switch. acpid runs lid-backlight for every lid
# event, and a oneshot runs it once at boot. Closed, the backlight is turned
# off after its value is kept under /run (gone at the next boot, so nothing
# stale is ever restored); open, that value comes back. The event's own text
# does not say open or closed the same way on every machine, so the kernel's
# state file decides. With neither a lid nor a backlight (the VM) the script
# does nothing and exits 0.
#
# tests/test-broadwell-config.nix pins the two logind settings and runs the
# script against a fake /sys. Runbook: docs/services/broadwell.md "Desktop".
{ pkgs, ... }:
let
  lidBacklight = pkgs.writeShellScript "lid-backlight" ''
    set -euo pipefail
    # The three roots are parameters of the test (tests/test-broadwell-config.nix).
    backlight_root=''${LID_BACKLIGHT_ROOT:-/sys/class/backlight}
    lid_state_dir=''${LID_LID_STATE_DIR:-/proc/acpi/button/lid}
    saved_dir=''${LID_BACKLIGHT_SAVED_DIR:-/run/broadwell-lid-backlight}

    # closed, open, or empty where no lid state file is readable.
    state=
    for file in "$lid_state_dir"/*/state; do
      [ -r "$file" ] || continue
      if grep -qw closed "$file"; then
        state=closed
      elif [ -z "$state" ]; then
        state=open
      fi
    done
    if [ -z "$state" ]; then
      echo "no readable lid state under $lid_state_dir: nothing done" >&2
      exit 0
    fi

    mkdir -p "$saved_dir"
    for dir in "$backlight_root"/*; do
      [ -r "$dir/brightness" ] && [ -w "$dir/brightness" ] || continue
      device=''${dir##*/}
      saved="$saved_dir/$device"
      if [ "$state" = closed ]; then
        # Kept once: a second event while closed must not make 0 the value to restore.
        [ -e "$saved" ] || cat "$dir/brightness" > "$saved"
        echo 0 > "$dir/brightness"
        [ ! -e "$dir/bl_power" ] || echo 4 > "$dir/bl_power"
        echo "lid closed: backlight $device off (it was $(cat "$saved"))"
      elif [ -e "$saved" ]; then
        [ ! -e "$dir/bl_power" ] || echo 0 > "$dir/bl_power"
        cat "$saved" > "$dir/brightness"
        echo "lid open: backlight $device back to $(cat "$saved")"
        rm -- "$saved"
      fi
    done
  '';
in
{
  services.logind.settings.Login = {
    HandleLidSwitch = "ignore";
    HandleLidSwitchExternalPower = "ignore";
  };

  services.acpid = {
    enable = true;
    handlers.lid-backlight = {
      event = "button/lid.*";
      action = "exec ${lidBacklight}";
    };
  };

  # After the unit that restores the saved brightness, so the restore cannot
  # light the panel of a lid that is closed.
  systemd.services.broadwell-lid-backlight = {
    description = "The backlight of a closed lid is off";
    after = [
      "systemd-udev-trigger.service"
      "systemd-backlight@backlight:intel_backlight.service"
    ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = lidBacklight;
    };
  };
}
