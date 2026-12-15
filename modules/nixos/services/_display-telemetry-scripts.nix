# The sampler of display-telemetry. Kept beside its module
# (display-telemetry.nix) in the shape of the other `_`-prefixed script
# files: a function of pkgs that returns script packages.
{ pkgs }:
{
  sampler = pkgs.writeShellApplication {
    name = "display-telemetry";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gawk
      pkgs.jq
      pkgs.ddcutil
      pkgs.systemd
    ];
    text = ''
      # Samples what the displays of this host are doing and publishes one
      # JSON file (schema 1).
      #
      # usage: display-telemetry {loop|once} <out-file> <interval-seconds> <connector>[:ddc|:plain] ...
      #
      # One sample holds, per configured DRM connector (DP-1, HDMI-A-1, ...),
      # what the kernel sees (connected, enabled, dpms, the EDID's model and
      # serial number) and, for a connector listed with ":ddc" while the
      # desktop drives it, what the display reports over DDC/CI (power mode,
      # brightness, color preset, input source, volume, mute, its own
      # usage-hour counter, its firmware level, and where the display has
      # them its picture mode, response time, adaptive sync, Black Stabilizer
      # and gamma mode). A display that does not answer reports "ddc": null
      # and "ddc_error": why (permission, no-bus, timeout, partial, silent);
      # that is a sample, not a failure.
      #
      # DDC/CI is read only while the connector is connected, enabled and
      # not blanked: a display the desktop has switched off is left alone.
      # This sampler never writes a VCP feature.
      #
      # The file is replaced by rename, so a reader never sees a half-written
      # sample. "measured_at" is the epoch second the sample started.
      set -euo pipefail

      ddc_timeout_seconds=20
      ddc_features=8

      usage() {
        echo "usage: display-telemetry {loop|once} <out-file> <interval-seconds> <connector>[:ddc|:plain] ..." >&2
      }

      log() {
        printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
      }

      fail() {
        log "error: $*"
        exit 1
      }

      # The one /sys/class/drm directory of a connector, e.g. card1-DP-1.
      connector_dir() {
        local dir count=0 found=""
        for dir in /sys/class/drm/card*-"$1"; do
          if [ -d "$dir" ]; then
            count=$((count + 1))
            found=$dir
          fi
        done
        if [ "$count" -ne 1 ]; then
          return 1
        fi
        printf '%s' "$found"
      }

      # A string descriptor of a display's EDID: fc is the model name, ff the
      # serial number. Nothing when the display is disconnected or names
      # itself in no descriptor.
      edid_descriptor() {
        local edid="$1/edid" tag="$2" raw
        local bytes=() i j code text char
        # A sysfs file reports a size of 0 whether or not it holds an EDID,
        # so the bytes themselves decide (a disconnected display has none).
        raw=$(od -An -tx1 -v -j54 -N72 "$edid" 2>/dev/null | tr -s ' \n' ' ') || return 0
        [ -n "$raw" ] || return 0
        read -r -a bytes <<< "$raw"
        for ((i = 0; i + 17 < ''${#bytes[@]}; i += 18)); do
          if [ "''${bytes[i]}" = 00 ] && [ "''${bytes[i + 1]}" = 00 ] && [ "''${bytes[i + 2]}" = 00 ] && [ "''${bytes[i + 3]}" = "$tag" ]; then
            text=""
            for ((j = i + 5; j <= i + 17; j++)); do
              printf -v code '%d' "0x''${bytes[j]}"
              [ "$code" -ne 10 ] || break
              printf -v char '%b' "\\$(printf '%03o' "$code")"
              text+=$char
            done
            printf '%s' "''${text%"''${text##*[! ]}"}"
            return 0
          fi
        done
      }

      # The i2c bus the kernel gives a connector for DDC/CI, e.g. i2c-10.
      connector_bus() {
        local link
        for link in "$1"/i2c-*; do
          if [ -e "$link" ]; then
            basename "$link"
            return 0
          fi
        done
        return 1
      }

      # A connector's attribute under /sys/class/drm; empty when unreadable.
      sysfs_value() {
        local value
        value=$(cat "$1/$2" 2>/dev/null) || return 0
        printf '%s' "$value"
      }

      # One DDC/CI read of the reported features. Sets ddc_reply to key=value
      # lines; returns 1 when the display does not answer or answers
      # incompletely, and then leaves ddcutil's output in ddc_raw and its exit
      # status in ddc_rc for ddc_failure. It sets variables, it does not print:
      # called in a $(...) it would set them in a subshell and the caller would
      # read an empty output as "partial" (seen 2026-12-15). The hex spellings
      # are ddcutil's --brief output. This monitor answers input source 0x00
      # while it shows its DisplayPort input (measured 2026-12-14 on the 31.5"
      # LG: the capability string lists 0x0f for DisplayPort-1), so both read
      # as DisplayPort-1.
      ddc_raw=""
      ddc_rc=0
      ddc_reply=""
      ddc_read() {
        ddc_raw=$(timeout --foreground "$ddc_timeout_seconds" ddcutil --bus "$1" getvcp 10 14 60 62 8D C0 C9 D6 15 F6 F7 F8 F9 FE --brief 2>&1) || ddc_rc=$?
        if [ "$ddc_rc" -ne 0 ]; then
          return 1
        fi
        ddc_reply=$(printf '%s\n' "$ddc_raw" | awk -v expected="$ddc_features" '
          function hex(text,  value, position, digit) {
            value = 0
            for (position = 1; position <= length(text); position++) {
              digit = index("0123456789abcdef", tolower(substr(text, position, 1))) - 1
              value = value * 16 + digit
            }
            return value
          }
          # The current value of a --brief line: the fourth field, except for
          # a CNC line, where the fourth and fifth are the maximum and the
          # seventh the value ("VCP F7 CNC x00 xff x00 x02" is 2).
          function current(type, plain, cnc) {
            return type == "CNC" ? cnc : plain
          }
          $1 != "VCP" { next }
          $2 == "10" && $3 == "C" { print "brightness=" $4; seen++; next }
          $2 == "14" && $3 == "SNC" {
            print "color_preset_code=" $4
            if ($4 == "x0b") print "color_preset=user1"
            else if ($4 == "x05") print "color_preset=6500k"
            else if ($4 == "x08") print "color_preset=9300k"
            else print "color_preset=" $4
            seen++
            next
          }
          $2 == "60" && $3 == "SNC" {
            print "input_code=" $4
            if ($4 == "x00" || $4 == "x0f") print "input=DisplayPort-1"
            else if ($4 == "x11") print "input=HDMI-1"
            else if ($4 == "x12") print "input=HDMI-2"
            else print "input=" $4
            seen++
            next
          }
          $2 == "62" && $3 == "C" { print "volume=" $4; seen++; next }
          $2 == "8D" && $3 == "SNC" {
            if ($4 == "x01") print "muted=true"
            else if ($4 == "x02") print "muted=false"
            else print "muted=" $4
            seen++
            next
          }
          $2 == "C0" && $3 == "C" { print "usage_hours=" $4; seen++; next }
          $2 == "C9" && $3 == "CNC" { print "firmware=\"" hex(substr($6, 2)) "." hex(substr($7, 2)) "\""; seen++; next }
          $2 == "D6" && $3 == "SNC" {
            print "power_mode_code=" $4
            if ($4 == "x01") print "power_mode=on"
            else if ($4 == "x02" || $4 == "x03" || $4 == "x04") print "power_mode=standby"
            else if ($4 == "x05") print "power_mode=off"
            else print "power_mode=" $4
            seen++
            next
          }
          # LG-specific codes, optional: they do not count towards "answered",
          # so a monitor without them still reads as answering. The names
          # follow the DDC map of another Realtek-era LG (cweiske.de/
          # protocols/lg-49U950A-W.htm, found 2026-12-15): the values this
          # monitor reports match the defaults of that map (custom, fast,
          # 50, mode 2), but nobody has compared them with its OSD yet. A
          # code that map does not name stays its number.
          $2 == "15" {
            value = current($3, $4, $7)
            print "picture_mode_code=" value
            if (value == "x01") print "picture_mode=reader"
            else if (value == "x06") print "picture_mode=color-weakness"
            else if (value == "x0b") print "picture_mode=custom"
            else if (value == "x0d") print "picture_mode=rts-game"
            else if (value == "x0e") print "picture_mode=custom-game"
            else if (value == "x0f") print "picture_mode=srgb"
            else if (value == "x1c") print "picture_mode=fps-game-1"
            else if (value == "x1d") print "picture_mode=fps-game-2"
            else if (value == "x1e") print "picture_mode=fps"
            else if (value == "x1f") print "picture_mode=rts"
            else if (value == "x20") print "picture_mode=photo"
            else if (value == "x27") print "picture_mode=hdr-effect"
            else if (value == "x30") print "picture_mode=cinema"
            else if (value == "x31") print "picture_mode=vivid"
            else print "picture_mode=" value
            next
          }
          $2 == "F6" { print "energy_saving_code=" current($3, $4, $7); next }
          $2 == "F7" {
            value = current($3, $4, $7)
            print "response_time_code=" value
            if (value == "x00") print "response_time=off"
            else if (value == "x01") print "response_time=faster"
            else if (value == "x02") print "response_time=fast"
            else if (value == "x03") print "response_time=normal"
            else print "response_time=" value
            next
          }
          $2 == "F8" {
            value = current($3, $4, $7)
            print "adaptive_sync_code=" value
            if (value == "x00") print "adaptive_sync=off"
            else if (value == "x02") print "adaptive_sync=basic"
            else if (value == "x03") print "adaptive_sync=extended"
            else print "adaptive_sync=" value
            next
          }
          $2 == "F9" { print "black_stabilizer=" hex(substr(current($3, $4, $7), 2)); next }
          $2 == "FE" {
            value = current($3, $4, $7)
            print "gamma_mode_code=" value
            if (value == "x02") print "gamma_mode=mode-1"
            else if (value == "x03") print "gamma_mode=mode-2"
            else if (value == "x04") print "gamma_mode=mode-3"
            else if (value == "x13") print "gamma_mode=mode-4"
            else print "gamma_mode=" value
            next
          }
          END { if (seen != expected) exit 1 }
        ')
      }

      # Why a DDC/CI read gave nothing, from ddcutil's output and status:
      #   permission  the i2c device node is not open to this user (the udev
      #               rule that gives it to the i2c group was not applied)
      #   no-bus      the kernel gives the connector no i2c bus
      #   timeout     ddcutil ran out of its time limit
      #   partial     ddcutil ended, but the display did not answer every feature
      #   silent      the bus is open and the display does not answer
      ddc_failure() {
        local text="$1" rc="$2"
        if [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; then
          printf 'timeout'
        elif printf '%s' "$text" | awk 'BEGIN { IGNORECASE = 1 } /permission denied|eacces|not readable and writable|insufficient permission/ { found = 1 } END { exit found ? 0 : 1 }'; then
          printf 'permission'
        elif [ "$rc" -eq 0 ]; then
          printf 'partial'
        else
          printf 'silent'
        fi
      }

      # The first line ddcutil printed, cut to one journal line.
      ddc_detail() {
        printf '%s\n' "$1" | awk 'NF { print substr($0, 1, 160); exit }'
      }

      # key=value lines on stdin as one JSON object: a value that is JSON
      # (a number, true, false) is parsed, anything else stays a string.
      lines_to_json() {
        jq -Rn 'reduce (inputs | select(length > 0)) as $line ({}; ($line | split("=")) as [$key, $value] | .[$key] = ($value | try fromjson catch $value))'
      }

      # Remembers per display whether DDC/CI answered, so the journal gets
      # one line per change and not one per sample.
      declare -A ddc_state=()
      note_ddc_state() {
        local connector="$1" state="$2"
        if [ "''${ddc_state[$connector]:-}" != "$state" ]; then
          ddc_state[$connector]=$state
          case "$state" in
            answers) log "$connector: DDC/CI answers" ;;
            permission) log "$connector: DDC/CI unreadable: the i2c device is not open to the i2c group (the udev rule was not applied to the node)" ;;
            no-bus) log "$connector: DDC/CI unreadable: the kernel gives this connector no i2c bus" ;;
            timeout) log "$connector: DDC/CI read ran out of its $ddc_timeout_seconds s limit" ;;
            partial) log "$connector: DDC/CI answers, but not every feature" ;;
            silent) log "$connector: DDC/CI silent: the bus is open and the display does not answer" ;;
            skipped) log "$connector: DDC/CI not read (the desktop does not drive this display)" ;;
          esac
        fi
      }

      write_sample() {
        local temporary="$out_file.tmp"
        jq -n --argjson measured_at "$1" --argjson displays "$2" \
          '{ schema: 1, measured_at: $measured_at, displays: $displays }' > "$temporary"
        mv -f "$temporary" "$out_file"
      }

      sample() {
        local started collected='{}' spec connector mode dir status enabled dpms model serial bus reply failure error detail
        started=$(date +%s)
        for spec in "''${displays[@]}"; do
          connector=''${spec%%:*}
          mode=''${spec#*:}
          dir=$(connector_dir "$connector") || fail "connector $connector: expected exactly one /sys/class/drm/card*-$connector directory"
          status=$(sysfs_value "$dir" status)
          enabled=$(sysfs_value "$dir" enabled)
          dpms=$(sysfs_value "$dir" dpms)
          model=$(edid_descriptor "$dir" fc)
          serial=$(edid_descriptor "$dir" ff)
          reply=null
          error=null
          detail=""
          if [ "$mode" = plain ]; then
            :
          elif [ "$status" = connected ] && [ "$enabled" = enabled ] && [ "$dpms" = On ]; then
            bus=$(connector_bus "$dir") || bus=""
            ddc_rc=0
            if [ -z "$bus" ]; then
              note_ddc_state "$connector" no-bus
              error='"no-bus"'
            elif ddc_read "''${bus#i2c-}"; then
              note_ddc_state "$connector" answers
              reply=$(printf '%s\n' "$ddc_reply" | lines_to_json)
            else
              failure=$(ddc_failure "$ddc_raw" "$ddc_rc")
              detail=$(ddc_detail "$ddc_raw")
              note_ddc_state "$connector" "$failure"
              error=$(printf '%s' "$failure" | jq -R .)
              reply=null
            fi
          else
            note_ddc_state "$connector" skipped
          fi
          collected=$(jq -cn \
            --arg connector "$connector" \
            --arg model "$model" \
            --arg serial "$serial" \
            --arg status "$status" \
            --arg enabled "$enabled" \
            --arg dpms "$dpms" \
            --argjson ddc "$reply" \
            --argjson ddc_error "$error" \
            --arg ddc_error_detail "$detail" \
            --argjson displays "$collected" \
            '$displays + { ($connector): {
                 model: ($model | if . == "" then null else . end),
                 serial: ($serial | if . == "" then null else . end),
                 connected: ($status == "connected"),
                 enabled: ($enabled == "enabled"),
                 dpms: ($dpms | if . == "" then null else . end),
                 ddc: $ddc,
                 # Why ddc is null while the desktop drives the display:
                 # permission, no-bus, timeout, partial or silent. Null
                 # when the display answers or is not read.
                 ddc_error: $ddc_error,
                 ddc_error_detail: ($ddc_error_detail | if . == "" then null else . end)
               } }')
        done
        write_sample "$started" "$collected"
      }

      [ "$#" -ge 4 ] || {
        usage
        exit 64
      }
      run_mode=$1
      out_file=$2
      interval=$3
      shift 3
      displays=("$@")
      case "$run_mode" in
        loop | once) ;;
        *)
          usage
          exit 64
          ;;
      esac
      if ! [[ "$interval" =~ ^[1-9][0-9]*$ ]]; then
        fail "the interval must be a whole number of seconds, got: $interval"
      fi
      for spec in "''${displays[@]}"; do
        case "$spec" in
          *:ddc | *:plain) ;;
          *) fail "a display is written <connector>:ddc or <connector>:plain, got: $spec" ;;
        esac
      done
      [ -d "$(dirname "$out_file")" ] || fail "the directory of $out_file does not exist"

      case "$run_mode" in
        once)
          sample
          ;;
        loop)
          trap 'log "stopped"; exit 0' TERM INT
          log "sampling ''${displays[*]} every ''${interval}s into $out_file"
          while true; do
            sample
            if [ -n "''${NOTIFY_SOCKET:-}" ]; then
              # The ping comes from a forked systemd-notify, which the service
              # manager accepts only under NotifyAccess = "all" (the unit in
              # display-telemetry.nix).
              systemd-notify WATCHDOG=1 || true
            fi
            sleep "$interval" || true
          done
          ;;
      esac
    '';
  };
}
