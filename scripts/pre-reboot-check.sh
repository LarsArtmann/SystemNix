#!/usr/bin/env bash
# Pre-reboot verification: statically audits the ENTIRE boot chain so a planned
# reboot cannot hit what the 2026-09-07 stuck boot hit (loader default pointing
# at a generation whose init existed only on the retired QLC store), nor the
# 2026-09-05 near-miss (activation exit-4 skipped the profile/bootloader write).
#
# Boot chain audited: loader.conf default -> entry file -> kernel+initrd on the
# ESP -> init path on the LIVE store -> profile anchoring (THREE-WAY: entry =
# profile = running system) -> closure sanity (incl. the generation the reboot
# will actually boot) -> initrd-required devices present -> btrfs health -> no
# zombie mounts -> quiet-window advisories (incl. the exit-4 predictor: failed
# units whose unit FILES changed) -> GC anchoring of boot entries (§10) ->
# boot mirror (§11: tree parity AND an armed path trigger) -> crash-capture
# contract of the generation the reboot boots (§12) -> mount points of that
# generation carry no symlink and are boot-optional outside the boot chain
# (§14, the 2026-11-30 nine-emergency-boots class).
#
# Run: nix run .#pre-reboot-check   (self-elevates to root; /boot is root-only)
# Exit: 0 = safe to reboot (warnings allowed), 1 = REBOOT BLOCKED (fix first).
set -euo pipefail

# Test hook: point BOOT_DIR at a fixture to negative-test the audit logic
# (must survive the sudo re-exec, hence re-materialized here).
BOOT_DIR="${BOOT_DIR:-/boot}"

# --- boot-mirror path-trigger verdict (pure) -----------------------------
# A path unit watches only while its target is INACTIVE: systemd parks it in
# SubState=running with the inotify watch REMOVED for as long as the
# triggered unit stays active, and re-arms it when that unit deactivates. A
# sync service parked `active (exited)` (RemainAfterExit=yes) therefore leaves
# the trigger deaf for the rest of the boot — live 2026-10-17 → 2026-11-22:
# 0 path-triggered syncs in 90 h while every check stayed green. §11 reads
# this verdict; `selftest` drives it through every state pair without root.
mirror_trigger_verdict() {
  local path_active="$1" path_sub="$2" svc_active="$3" svc_sub="$4"
  if [ "$path_active" != "active" ]; then
    echo dead
  elif [ "$path_sub" = "waiting" ]; then
    echo ok
  elif [ "$path_sub" != "running" ]; then
    echo dead
  elif [ "$svc_active" = "active" ] && [ "$svc_sub" = "exited" ]; then
    echo deaf
  elif [ "$svc_active" = "inactive" ] || [ "$svc_active" = "failed" ]; then
    echo transitional
  else
    echo busy
  fi
}

# Reads both units' state pair (two `--value` lines per unit) into
# MIRROR_*_STATE/_SUB and sets MIRROR_VERDICT. Each `read` takes ONE line.
mirror_trigger_probe() {
  local path_pair svc_pair
  path_pair="$(systemctl show "$MIRROR_PATH_UNIT" -p ActiveState --value -p SubState --value 2>/dev/null || true)"
  svc_pair="$(systemctl show "$MIRROR_SVC_UNIT" -p ActiveState --value -p SubState --value 2>/dev/null || true)"
  {
    read -r MIRROR_PATH_STATE || true
    read -r MIRROR_PATH_SUB || true
  } <<<"$path_pair"
  {
    read -r MIRROR_SVC_STATE || true
    read -r MIRROR_SVC_SUB || true
  } <<<"$svc_pair"
  MIRROR_VERDICT="$(mirror_trigger_verdict "$MIRROR_PATH_STATE" "$MIRROR_PATH_SUB" "$MIRROR_SVC_STATE" "$MIRROR_SVC_SUB")"
}

# --- crash-capture contract verdict (pure) ---------------------------------
# kdump is configured (crashkernel=512M) yet from 2026-11-17 to 2026-11-25
# every capture died with ZERO evidence while kexec_crash_loaded read 1: the
# capture kernel booted the normal systemd userspace, applied the host sysctl
# bag (vm.min_free_kbytes = 2097152) inside the 512M reservation and
# OOM-panicked, and the crashed kernel kexec'd BEFORE its kmsg dump, so pstore
# stayed empty too. The crash image is loaded ONCE per boot with the BOOTING
# generation's init baked in, so a deploy never reloads it: the contract that
# counts is the one of the generation the REBOOT boots. §12 reads it from that
# generation's loader entry; `selftest` drives the table without root.

# kdump_unit_has_condition <unit text> <condition line>
# True when the text carries the EXACT unit line (whitespace-normalized, so
# the systemd-accepted `Key = value` spacing counts too). Line-exact on
# purpose: ConditionPathExists=!/proc/vmcore and ConditionPathExists=/proc/vmcore
# are opposite verdicts, and a substring match would conflate them.
kdump_unit_has_condition() {
  local text="$1" want="$2" line
  local -a words
  while IFS= read -r line; do
    read -r -a words <<<"$line" || true
    [ "${#words[@]}" -gt 0 ] || continue
    line="${words[*]}"
    [ "${line// /}" = "$want" ] && return 0
  done <<<"$text"
  return 1
}

# kdump_unit_line_has <unit text> <key> <value>
# True when a `<Key>=...` line of the text lists <value> among its words
# (whitespace-normalized like kdump_unit_has_condition). A unit carries
# several Before=/WantedBy= entries on one line, so a whole-line compare
# cannot see one of them.
kdump_unit_line_has() {
  local text="$1" key="$2" value="$3" line w
  local -a words values
  while IFS= read -r line; do
    read -r -a words <<<"$line" || true
    [ "${#words[@]}" -gt 0 ] || continue
    # `Key=v1 v2` and `Key = v1 v2` are the same line to systemd.
    case "${words[0]}" in
    "$key="*) values=("${words[0]#*=}" "${words[@]:1}") ;;
    "$key")
      case "${words[1]-}" in
      "=") values=("${words[@]:2}") ;;
      "="*) values=("${words[1]#=}" "${words[@]:2}") ;;
      *) continue ;;
      esac
      ;;
    *) continue ;;
    esac
    for w in "${values[@]}"; do
      [ "$w" = "$value" ] && return 0
    done
  done <<<"$text"
  return 1
}

# kdump_unit_bool <unit text> <key> <true|false>
# True when the text carries `<key>=<value>` with the boolean the key must
# have. systemd reads yes/true/1/on and no/false/0/off alike, and NixOS renders
# unitConfig booleans as true/false (VM-seen 2026-12-02: a `yes`-only leg
# failed against the real unit).
kdump_unit_bool() {
  local text="$1" key="$2" want="$3" line v
  local -a words
  while IFS= read -r line; do
    read -r -a words <<<"$line" || true
    [ "${#words[@]}" -gt 0 ] || continue
    case "${words[0]}" in
    "$key="*) v="${words[0]#*=}" ;;
    "$key")
      case "${words[1]-}" in
      "=") v="${words[2]-}" ;;
      "="*) v="${words[1]#=}" ;;
      *) continue ;;
      esac
      ;;
    *) continue ;;
    esac
    case "$v" in
    yes | true | 1 | on) v=true ;;
    no | false | 0 | off) v=false ;;
    *) return 1 ;;
    esac
    [ "$v" = "$want" ]
    return $?
  done <<<"$text"
  return 1
}

# kdump_capture_verdict <kernel options line> <systemd-sysctl unit + drop-in text>
#                       <kdump-capture-boot-sysctl.service text> <kdump-save.service text>
#                       <kdump-capture-deadman.service text>
# Prints `disabled` when the options carry no crashkernel= (nothing to capture
# with, the contract does not apply), else the space-separated broken legs,
# else `ok`. An EMPTY unit text = the unit file is missing; an EMPTY options
# line = unreadable (its two legs are then not judged).
#
# Since 2026-12-02 (freeze #68) the contract also covers WHERE the save runs:
# a capture boot is a boot of the booting generation against the current
# disks, its mount chain can fail and isolate everything into emergency mode.
# kdump-save must be wanted by and ordered before local-fs.target, and both
# it and the deadman must survive that isolation (DefaultDependencies=no,
# IgnoreOnIsolate=yes); the deadman returns a capture boot that could not save.
kdump_capture_verdict() {
  local options="$1" sysctl_text="$2" capture_text="$3" save_text="$4" deadman_text="${5:-}" verdict=""
  if [ -n "$options" ]; then
    case " $options " in
    *" crashkernel="*) ;;
    *)
      echo disabled
      return 0
      ;;
    esac
    case " $options " in
    *" crash_kexec_post_notifiers "*) ;;
    *) verdict="no-post-notifiers" ;;
    esac
  fi
  kdump_unit_has_condition "$sysctl_text" 'ConditionPathExists=!/proc/vmcore' || verdict="$verdict no-sysctl-condition"
  kdump_unit_has_condition "$capture_text" 'ConditionPathExists=/proc/vmcore' || verdict="$verdict no-capture-sysctl-unit"
  if ! kdump_unit_has_condition "$save_text" 'ConditionPathExists=/proc/vmcore'; then
    verdict="$verdict no-save-unit"
  else
    kdump_unit_line_has "$save_text" WantedBy local-fs.target &&
      kdump_unit_line_has "$save_text" Before local-fs.target || verdict="$verdict save-not-early"
    kdump_unit_bool "$save_text" DefaultDependencies false &&
      kdump_unit_bool "$save_text" IgnoreOnIsolate true || verdict="$verdict save-stops-on-isolate"
  fi
  if [ -z "$deadman_text" ]; then
    verdict="$verdict no-deadman-unit"
  else
    kdump_unit_has_condition "$deadman_text" 'ConditionPathExists=/proc/vmcore' || verdict="$verdict deadman-condition"
    kdump_unit_bool "$deadman_text" DefaultDependencies false &&
      kdump_unit_bool "$deadman_text" IgnoreOnIsolate true || verdict="$verdict deadman-stops-on-isolate"
  fi
  verdict="${verdict# }"
  echo "${verdict:-ok}"
}

# kdump_read_unit <systemd unit dir> <unit>
# The unit file plus every file of its <unit>.d/ drop-in dir as one text (a
# NixOS drop-in is where unitConfig lands). Prints nothing when the unit file
# itself is missing; an unreadable piece is skipped, never fatal.
kdump_read_unit() {
  local dir="$1" unit="$2" f part text=""
  [ -f "$dir/$unit" ] || return 0
  for f in "$dir/$unit" "$dir/$unit.d"/*; do
    [ -f "$f" ] || continue
    if part="$(cat "$f" 2>/dev/null)"; then
      text="$text$part"$'\n'
    fi
  done
  printf '%s' "$text"
}

# kdump_next_boot_entry <loader entries dir> <loader.conf> <entry §1 resolved>
# Prints the entry file the next boot loads, or nothing when none is
# resolvable. §1's default wins when it named a single entry; otherwise
# loader.conf `preferred` does: NixOS writes it next to `default nixos-*`
# (boot counting on) and systemd-boot boots it ahead of the glob unless its
# boot counter ran out. Boot counting renames the file with a
# `+<tries>[-<attempts>]` suffix, so the bare id and the suffixed form both
# resolve.
kdump_next_boot_entry() {
  local entries="$1" loader_conf="$2" default_entry="$3" key value f
  if [ -n "$default_entry" ] && [ -f "$entries/$default_entry" ]; then
    echo "$entries/$default_entry"
    return 0
  fi
  while read -r key value _; do
    [ "$key" != "preferred" ] || {
      value="${value%$'\r'}"
      for f in "$entries/$value" "$entries/${value%.conf}"+*.conf; do
        [ -f "$f" ] || continue
        echo "$f"
        return 0
      done
    }
  done 2>/dev/null <"$loader_conf" || true
  return 0
}

# fstab_mount_verdict <mount point> <fstab options>
# boot-critical: /, /nix, /boot (or below), or the x-initrd.mount option — a
# failed mount here IS an unbootable system, so it stays Required by design.
# optional: `nofail`, or `noauto` without x-systemd.automount (no unit is
# generated for it at all). required: everything else — systemd-fstab-generator
# wires the mount, or with x-systemd.automount the automount unit, as
# Requires=local-fs.target, so ONE refusing automount is emergency mode with
# no Desktop (evo-x2, nine boots 2026-11-30/12-01: HM symlinks sat at the
# non-nofail go-cache automount paths, "Mount path ... is not canonical").
# Mirrors mount-boot-safety-audit at eval time; §14 reads it per fstab line.
fstab_mount_verdict() {
  local mountpoint="$1" options="$2"
  case "$mountpoint" in
  / | /nix | /boot | /boot/*)
    echo boot-critical
    return 0
    ;;
  esac
  case ",$options," in
  *,x-initrd.mount,*)
    echo boot-critical
    return 0
    ;;
  *,nofail,*)
    echo optional
    return 0
    ;;
  esac
  case ",$options," in
  *,noauto,*)
    case ",$options," in
    *,x-systemd.automount,*) ;;
    *)
      echo optional
      return 0
      ;;
    esac
    ;;
  esac
  echo required
}

if [ "${1:-}" = "selftest" ]; then
  # Pure leg: no root, no hardware — runs in the nix flake check sandbox.
  selftest_fails=0
  selftest_expect() {
    local expected="$1" got
    got="$(mirror_trigger_verdict "$2" "$3" "$4" "$5")"
    if [ "$got" != "$expected" ]; then
      echo "FAIL: verdict($2 $3 $4 $5) = $got, expected $expected"
      selftest_fails=$((selftest_fails + 1))
    fi
  }
  selftest_expect ok active waiting inactive dead
  selftest_expect ok active waiting failed failed
  selftest_expect deaf active running active exited
  selftest_expect busy active running activating start
  selftest_expect busy active running active running
  selftest_expect busy active running deactivating stop
  selftest_expect transitional active running inactive dead
  selftest_expect transitional active running failed failed
  selftest_expect dead inactive dead inactive dead
  selftest_expect dead active dead inactive dead
  selftest_expect dead failed failed active exited
  selftest_expect dead "" "" "" ""
  # Parser leg: the probe must split the two-line `--value` pair per unit —
  # a one-line read reports SubState empty and mis-files DEAF as NOT armed
  # (caught by the live gate 2026-11-22, never by the pure table above).
  MIRROR_PATH_UNIT=selftest.path
  MIRROR_SVC_UNIT=selftest.service
  systemctl() {
    if [ "$2" = "$MIRROR_PATH_UNIT" ]; then
      printf 'active\nrunning\n'
    else
      printf 'active\nexited\n'
    fi
  }
  mirror_trigger_probe
  if [ "$MIRROR_PATH_SUB" = "running" ] && [ "$MIRROR_SVC_SUB" = "exited" ] && [ "$MIRROR_VERDICT" = "deaf" ]; then
    echo "parser leg OK (deaf pair)"
  else
    echo "FAIL: probe parsed path=$MIRROR_PATH_STATE/$MIRROR_PATH_SUB svc=$MIRROR_SVC_STATE/$MIRROR_SVC_SUB verdict=$MIRROR_VERDICT (expected deaf)"
    selftest_fails=$((selftest_fails + 1))
  fi
  systemctl() { printf 'inactive\ndead\n'; }
  mirror_trigger_probe
  if [ "$MIRROR_VERDICT" != "dead" ]; then
    echo "FAIL: not-loaded pair gave verdict $MIRROR_VERDICT (expected dead)"
    selftest_fails=$((selftest_fails + 1))
  fi
  systemctl() { return 127; }
  mirror_trigger_probe
  if [ "$MIRROR_VERDICT" != "dead" ]; then
    echo "FAIL: unavailable systemctl gave verdict $MIRROR_VERDICT (expected dead, never a crash)"
    selftest_fails=$((selftest_fails + 1))
  fi
  # Crash-capture contract (§12), pure table: kdump disabled, the fixed
  # generation, each broken leg alone and all four together, and the polarity
  # traps (a positive condition on systemd-sysctl or a negative one on a
  # capture unit must NOT read as the contract). Nothing read this contract
  # until 2026-11-25: two panics, zero evidence, kexec_crash_loaded reading 1.
  selftest_kdump() {
    local expected="$1" got
    got="$(kdump_capture_verdict "$2" "$3" "$4" "$5" "${6:-}")"
    if [ "$got" != "$expected" ]; then
      echo "FAIL: kdump verdict($2) = '$got', expected '$expected'"
      selftest_fails=$((selftest_fails + 1))
    fi
  }
  kd_opts_fixed="init=/nix/store/fixed-nixos-system-evo-x2-1/init crashkernel=512M crash_kexec_post_notifiers loglevel=7"
  kd_sysctl="[Unit]
ConditionPathExists=!/proc/vmcore"
  kd_capture="[Unit]
ConditionPathExists=/proc/vmcore"
  # The save unit as it was until 2026-12-02 (wanted by rescue.target) and as
  # the freeze-#68 fix ships it; the deadman is new that day.
  kd_save="[Unit]
ConditionPathExists=/proc/vmcore"
  kd_save_early="[Unit]
Before=local-fs.target
ConditionPathExists=/proc/vmcore
DefaultDependencies=false
IgnoreOnIsolate=true
[Install]
WantedBy=local-fs.target"
  kd_deadman="[Unit]
After=systemd-journald.service
ConditionPathExists=/proc/vmcore
DefaultDependencies=false
IgnoreOnIsolate=true
[Service]
Environment=KDUMP_DEADMAN_DELAY=300
[Install]
WantedBy=sysinit.target"
  selftest_kdump disabled "init=/nix/store/off-nixos-system-evo-x2-1/init loglevel=7" "$kd_sysctl" "" ""
  selftest_kdump ok "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "$kd_save_early" "$kd_deadman"
  selftest_kdump no-post-notifiers "init=/nix/store/fixed-nixos-system-evo-x2-1/init crashkernel=512M loglevel=7" "$kd_sysctl" "$kd_capture" "$kd_save_early" "$kd_deadman"
  selftest_kdump no-sysctl-condition "$kd_opts_fixed" "[Unit]" "$kd_capture" "$kd_save_early" "$kd_deadman"
  selftest_kdump no-capture-sysctl-unit "$kd_opts_fixed" "$kd_sysctl" "" "$kd_save_early" "$kd_deadman"
  selftest_kdump no-save-unit "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "" "$kd_deadman"
  selftest_kdump "no-post-notifiers no-sysctl-condition no-capture-sysctl-unit no-save-unit no-deadman-unit" "crashkernel=512M" "" "" "" ""
  selftest_kdump no-sysctl-condition "$kd_opts_fixed" "$kd_capture" "$kd_capture" "$kd_save_early" "$kd_deadman"
  selftest_kdump no-capture-sysctl-unit "$kd_opts_fixed" "$kd_sysctl" "$kd_sysctl" "$kd_save_early" "$kd_deadman"
  selftest_kdump no-save-unit "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "# ConditionPathExists=/proc/vmcore" "$kd_deadman"
  selftest_kdump disabled "xcrashkernel=512M" "$kd_sysctl" "$kd_capture" "$kd_save" ""
  selftest_kdump no-post-notifiers "crashkernel=512M crash_kexec_post_notifiers_bogus" "$kd_sysctl" "$kd_capture" "$kd_save_early" "$kd_deadman"
  # Where the save runs (freeze #68): the rescue.target unit (late AND
  # isolate-able), a late unit that survives isolation, a save that an
  # emergency isolation stops, a missing deadman, a deadman that would also
  # reboot a normal boot (no /proc/vmcore condition), one isolation stops.
  selftest_kdump "save-not-early save-stops-on-isolate" "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "$kd_save" "$kd_deadman"
  selftest_kdump save-not-early "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "${kd_save_early/Before=local-fs.target/Before=rescue.target}" "$kd_deadman"
  selftest_kdump save-stops-on-isolate "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "${kd_save_early/IgnoreOnIsolate=true/}" "$kd_deadman"
  selftest_kdump save-stops-on-isolate "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "${kd_save_early/DefaultDependencies=false/DefaultDependencies=yes}" "$kd_deadman"
  selftest_kdump no-deadman-unit "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "$kd_save_early" ""
  selftest_kdump deadman-condition "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "$kd_save_early" "${kd_deadman/ConditionPathExists=/proc/vmcore/ConditionPathExists=/nonexistent}"
  selftest_kdump deadman-stops-on-isolate "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "$kd_save_early" "${kd_deadman/IgnoreOnIsolate=true/IgnoreOnIsolate=no}"
  # Spacing, several values on one line and the yes/no spellings of the two
  # booleans must still read as present.
  selftest_kdump ok "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "[Unit]
Before = sysinit.target local-fs.target other.target
ConditionPathExists=/proc/vmcore
DefaultDependencies = no
IgnoreOnIsolate=yes
[Install]
WantedBy=multi-user.target local-fs.target" "$kd_deadman"
  selftest_kdump save-stops-on-isolate "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "${kd_save_early/DefaultDependencies=false/DefaultDependencies=on}" "$kd_deadman"
  selftest_kdump deadman-stops-on-isolate "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "$kd_save_early" "${kd_deadman/IgnoreOnIsolate=true/IgnoreOnIsolate=0}"
  selftest_kdump deadman-stops-on-isolate "$kd_opts_fixed" "$kd_sysctl" "$kd_capture" "$kd_save_early" "${kd_deadman/DefaultDependencies=false/DefaultDependencies=bogus}"
  # Parser legs (the table reads no file): the unit reader folds the drop-in
  # dir into the unit text and reads a missing unit as empty; the entry
  # resolver falls back from §1's unresolved default glob to loader.conf
  # `preferred`, through the boot-counting `+tries` suffix.
  kd_fix="$(mktemp -d)"
  trap '[ -n "${kd_fix:-}" ] && rm -rf -- "$kd_fix"' EXIT
  mkdir -p "$kd_fix/entries" "$kd_fix/etc/systemd/system/systemd-sysctl.service.d"
  printf '[Unit]\nDescription=Apply Kernel Variables\n' >"$kd_fix/etc/systemd/system/systemd-sysctl.service"
  printf '[Unit]\nConditionPathExists = !/proc/vmcore\n' >"$kd_fix/etc/systemd/system/systemd-sysctl.service.d/overrides.conf"
  if kdump_unit_has_condition "$(kdump_read_unit "$kd_fix/etc/systemd/system" systemd-sysctl.service)" 'ConditionPathExists=!/proc/vmcore' &&
    [ -z "$(kdump_read_unit "$kd_fix/etc/systemd/system" kdump-save.service)" ]; then
    echo "kdump parser leg OK (drop-in condition folded in, missing unit reads empty)"
  else
    echo "FAIL: kdump unit reader lost the drop-in condition or the missing-unit shape"
    selftest_fails=$((selftest_fails + 1))
  fi
  printf 'timeout 1\npreferred nixos-aaaa.conf\ndefault nixos-*\n' >"$kd_fix/loader.conf"
  printf 'title NixOS\noptions init=/nix/store/off-nixos-system-evo-x2-1/init loglevel=7\n' >"$kd_fix/entries/nixos-old+3.conf"
  printf 'title NixOS\noptions init=/nix/store/fixed-nixos-system-evo-x2-1/init crashkernel=512M\n' >"$kd_fix/entries/nixos-aaaa+3.conf"
  kd_entry="$(kdump_next_boot_entry "$kd_fix/entries" "$kd_fix/loader.conf" "")"
  if [ "$kd_entry" = "$kd_fix/entries/nixos-aaaa+3.conf" ] &&
    [ "$(kdump_next_boot_entry "$kd_fix/entries" "$kd_fix/loader.conf" "nixos-old+3.conf")" = "$kd_fix/entries/nixos-old+3.conf" ] &&
    [ -z "$(kdump_next_boot_entry "$kd_fix/entries" "$kd_fix/no-loader.conf" "")" ]; then
    echo "kdump parser leg OK (preferred +tries entry, default wins, nothing resolvable stays empty)"
  else
    echo "FAIL: entry resolver gave '$kd_entry' (expected the +tries preferred entry)"
    selftest_fails=$((selftest_fails + 1))
  fi
  # Mount-point verdicts (§14), pure table: boot-critical stays Required by
  # design, `nofail` (anywhere in the list) is optional, `noauto` alone is
  # optional ONLY without x-systemd.automount — the exact hole that let
  # generations 1027-1036 pass the pre-deploy "mount safety" check while
  # their go-cache automounts were Required by local-fs.target.
  selftest_mount() {
    local expected="$1" got
    got="$(fstab_mount_verdict "$2" "$3")"
    if [ "$got" != "$expected" ]; then
      echo "FAIL: mount verdict($2 $3) = '$got', expected '$expected'"
      selftest_fails=$((selftest_fails + 1))
    fi
  }
  selftest_mount boot-critical / "subvol=@,compress=zstd,commit=300"
  selftest_mount boot-critical /nix "subvol=nix,x-initrd.mount"
  selftest_mount boot-critical /boot "fmask=0077,dmask=0077"
  selftest_mount optional /mnt/buildcache "nofail,x-systemd.automount,x-systemd.device-timeout=2s"
  selftest_mount optional /home/lars/.cache/nix "noauto,x-systemd.automount,x-systemd.idle-timeout=10min,nofail"
  selftest_mount optional /mnt/btrfs-root "noauto,x-systemd.idle-timeout=10min"
  selftest_mount required /home/lars/.cache/go-build "noauto,x-systemd.automount,x-systemd.mount-timeout=90s"
  selftest_mount required /data "compress=zstd:3,commit=300"
  selftest_mount optional /boot-mirror "fmask=0077,dmask=0077,nofail"
  selftest_mount required /mnt/pool "compress=zstd,commit=300,x-systemd.device-bound"
  if [ "$selftest_fails" -ne 0 ]; then
    echo "pre-reboot-check trigger-verdict selftest: $selftest_fails FAIL"
    exit 1
  fi
  echo "pre-reboot-check trigger-verdict selftest OK (12 state pairs)"
  echo "pre-reboot-check kdump-capture-contract selftest OK (23 verdict cases + 2 parser legs)"
  echo "pre-reboot-check mount-point-verdict selftest OK (10 verdict cases)"
  exit 0
fi

# /boot and /nix/var/nix/profiles are root-only on this box; re-exec once.
# NOTE: a nix-store sudo can never be setuid (read-only store) — the real one
# is NixOS's security wrapper, addressed by absolute path because the packaged
# app's PATH excludes it (live failure 2026-09-07: "must be owned by uid 0").
if [ "$(id -u)" -ne 0 ]; then
  SUDO=/run/wrappers/bin/sudo
  [ -x "$SUDO" ] || SUDO="$(command -v sudo || true)"
  if [ -z "$SUDO" ]; then
    echo "✗ this audit needs root (reads /boot) and no sudo was found"
    exit 1
  fi
  # Preserve PATH through the re-exec: sudo's secure_path would strip the
  # wrapper's runtimeInputs (btrfs/nix/jq live in the nix store), silently
  # degrading every downstream probe into 2>/dev/null = phantom-green gates.
  exec "$SUDO" env PATH="$PATH" BOOT_DIR="$BOOT_DIR" bash "$0" "$@"
fi

PASS=0
FAIL=0
WARN=0

pass() {
  echo "  ✓ $1"
  PASS=$((PASS + 1))
}
fail() {
  echo "  ✗ $1"
  FAIL=$((FAIL + 1))
}
warn() {
  echo "  ⚠ $1"
  WARN=$((WARN + 1))
}

# Resolve a kernel/initrd line ("/EFI/nixos/...") against the ESP mount.
efi_path() { printf '%s%s' "$BOOT_DIR" "$1"; }

echo "=== Pre-Reboot Boot-Chain Verification ==="
echo ""

# 1. Loader default entry (the thing the machine will ACTUALLY boot)
echo "1. Loader default entry"
DEFAULT_ENTRY=""
LOADER_CONF="$BOOT_DIR/loader/loader.conf"
if [ ! -f "$LOADER_CONF" ]; then
  fail "missing $LOADER_CONF — bootloader config unreadable"
elif [ ! -d "$BOOT_DIR/loader/entries" ]; then
  fail "missing $BOOT_DIR/loader/entries/"
elif [ ! -s "$LOADER_CONF" ]; then
  # No silent probes: an EMPTY loader.conf parses fine and silently degrades to
  # sort-key ordering — that must be a finding, not an invisible skip.
  fail "$LOADER_CONF is EMPTY — systemd-boot falls back to sort-key order with no auditable default"
else
  DEFAULT_ENTRY="$(awk '$1 == "default" { print $2; exit }' "$LOADER_CONF" || true)"
  if [ -z "$DEFAULT_ENTRY" ]; then
    warn "loader.conf has no 'default' line — systemd-boot will pick by sort-key; auditing ALL entries strictly (§3)"
  elif [ "${DEFAULT_ENTRY#@}" != "$DEFAULT_ENTRY" ]; then
    warn "default is the special selector '$DEFAULT_ENTRY' (EFI-var state, not statically readable) — auditing ALL entries strictly (§3)"
    DEFAULT_ENTRY=""
  elif [[ $DEFAULT_ENTRY =~ ^[0-9]+$ ]]; then
    # loader.conf(5): 'default' may be a menu INDEX (0-based, systemd-boot's
    # runtime sort order) — it is NOT a filename and cannot be resolved to one
    # without replicating the boot menu sort. Treat like the special-selector
    # case (audit ALL entries strictly), but still verify the index is in range.
    ENTRY_COUNT="$(find "$BOOT_DIR/loader/entries" -maxdepth 1 -name '*.conf' -type f | wc -l)"
    if [ "$DEFAULT_ENTRY" -lt "$ENTRY_COUNT" ]; then
      warn "default is menu index $DEFAULT_ENTRY of $ENTRY_COUNT entries (runtime order, not a file) — auditing ALL entries strictly (§3)"
    else
      fail "default menu index $DEFAULT_ENTRY is out of range ($ENTRY_COUNT entries found)"
    fi
    DEFAULT_ENTRY=""
  elif [ -f "$BOOT_DIR/loader/entries/$DEFAULT_ENTRY" ]; then
    pass "default entry present: $DEFAULT_ENTRY"
  else
    # loader.conf(5) allows entry-ID GLOBS in 'default' — expand before declaring it dead.
    # Two shapes must resolve: an unrenamed `<name>.conf`, and a boot-counting
    # `<name>+<tries>[-<attempts>].conf` (systemd-boot renames an entry that has not
    # completed a boot while 'default' keeps the plain name). compgen -G cannot be
    # used: programmable completion is compiled out of nixpkgs' plain bash, which is
    # what runs this script, so the expansion goes through a nullglob loop.
    ENTRY_STEM="${DEFAULT_ENTRY%.conf}"
    mapfile -t GLOB_MATCHES < <(
      shopt -s nullglob
      for f in \
        "$BOOT_DIR"/loader/entries/"$ENTRY_STEM".conf \
        "$BOOT_DIR"/loader/entries/"$ENTRY_STEM"+[0-9]*.conf \
        "$BOOT_DIR"/loader/entries/"$ENTRY_STEM" \
        "$BOOT_DIR"/loader/entries/$DEFAULT_ENTRY; do
        [ -f "$f" ] && printf '%s\n' "$f"
      done | sort -u
    )
    if [ "${#GLOB_MATCHES[@]}" -eq 1 ]; then
      DEFAULT_ENTRY="$(basename "${GLOB_MATCHES[0]}")"
      pass "default entry resolved to one entry: $DEFAULT_ENTRY"
    elif [ "${#GLOB_MATCHES[@]}" -gt 1 ]; then
      warn "default resolves to ${#GLOB_MATCHES[@]} entries — systemd-boot sorts by version; auditing ALL strictly (§3)"
      DEFAULT_ENTRY=""
    else
      fail "default entry file missing: $DEFAULT_ENTRY"
      DEFAULT_ENTRY=""
    fi
  fi
fi

# 2. Default entry: kernel + initrd on the ESP, init on the LIVE store.
#    The 2026-09-07 stuck boot passed every earlier stage and died exactly here:
#    init= existed on the old store while the flipped fstab mounts /nix from
#    the new one. File existence on the live store is the authoritative check —
#    entry titles and generation numbers LIE across a store swap.
echo ""
echo "2. Default entry boot assets"
ENTRY_VERSION=""
DEFAULT_INIT=""
if [ -n "$DEFAULT_ENTRY" ]; then
  E="$BOOT_DIR/loader/entries/$DEFAULT_ENTRY"
  ENTRY_VERSION="$(awk '/^version /{ $1=""; sub(/^ /,""); print; exit }' "$E" || true)"
  [ -n "$ENTRY_VERSION" ] && echo "  booting: $ENTRY_VERSION"

  KLINE="$(awk '$1 == "linux" { print $2; exit }' "$E" || true)"
  ILINE="$(awk '$1 == "initrd" { print $2; exit }' "$E" || true)"
  DEFAULT_INIT="$(grep -ao 'init=[^ ]*' "$E" | head -1 | cut -d= -f2- || true)"

  if [ -n "$KLINE" ] && [ -f "$(efi_path "$KLINE")" ]; then
    pass "kernel on ESP: $KLINE"
  else
    fail "kernel missing on ESP: ${KLINE:-<no linux line>}"
  fi
  if [ -n "$ILINE" ] && [ -f "$(efi_path "$ILINE")" ]; then
    pass "initrd on ESP: $ILINE"
  else
    fail "initrd missing on ESP: ${ILINE:-<no initrd line>}"
  fi

  if [ -n "$DEFAULT_INIT" ] && [ -x "$DEFAULT_INIT" ]; then
    pass "init exists on live store: $DEFAULT_INIT"
  elif [ -n "$DEFAULT_INIT" ]; then
    fail "init NOT on live store: $DEFAULT_INIT (stale entry across a store swap? this is the 2026-09-07 stuck-boot class)"
  else
    fail "default entry has no init= line"
  fi
else
  echo "  (no single default resolved — every entry's assets are audited in §3)"
fi

# 3. Whole menu audit — emergency menu picks must never land on a landmine.
#    Missing init on the DEFAULT is fatal (above); missing on rollback entries
#    only degrades the fallback ladder (normal after GC prunes old generations).
echo ""
echo "3. Boot menu audit"
ENTRY_COUNT=0
DEAD_ENTRIES=0
STRICT_MODE=0
[ -z "$DEFAULT_ENTRY" ] && STRICT_MODE=1
for E in "$BOOT_DIR"/loader/entries/nixos-*.conf; do
  [ -f "$E" ] || continue
  ENTRY_COUNT=$((ENTRY_COUNT + 1))
  INIT="$(grep -ao 'init=[^ ]*' "$E" | head -1 | cut -d= -f2- || true)"
  if [ -z "$INIT" ] || [ ! -e "$INIT" ]; then
    DEAD_ENTRIES=$((DEAD_ENTRIES + 1))
    warn "unbootable menu entry: $(basename "$E") -> ${INIT:-<no init=>}"
  fi
  # Strict mode (no statically resolvable default): the sort-key winner is
  # unknown, so EVERY entry gets the full §2 asset audit, not just init=.
  if [ "$STRICT_MODE" -eq 1 ]; then
    KLINE="$(awk '$1 == "linux" { print $2; exit }' "$E" || true)"
    ILINE="$(awk '$1 == "initrd" { print $2; exit }' "$E" || true)"
    if [ -z "$KLINE" ] || [ ! -f "$(efi_path "$KLINE")" ]; then
      warn "strict: kernel missing on ESP for $(basename "$E"): ${KLINE:-<no linux line>}"
    fi
    if [ -z "$ILINE" ] || [ ! -f "$(efi_path "$ILINE")" ]; then
      warn "strict: initrd missing on ESP for $(basename "$E"): ${ILINE:-<no initrd line>}"
    fi
  fi
done
if [ "$ENTRY_COUNT" -eq 0 ]; then
  fail "no boot entries found"
else
  if [ "$DEAD_ENTRIES" -eq 0 ]; then
    pass "all $ENTRY_COUNT menu entries bootable from the live store"
  else
    warn "$DEAD_ENTRIES of $ENTRY_COUNT entries unbootable (rollback ladder degraded; default is what matters)"
  fi
fi

# 4. Profile anchoring — the 2026-09-05/09-07 exit-4 class: nh can activate a
#    config but SKIP the numbered-profile bump, so the next reboot silently
#    reverts. Entry wins for THIS boot; profile mismatch is a warn because it
#    is expected after any deploy that has not rebooted yet.
echo ""
echo "4. Profile anchoring"
PROFILE_TARGET="$(readlink -f /nix/var/nix/profiles/system 2>/dev/null || true)"
CURRENT_TARGET="$(readlink -f /run/current-system 2>/dev/null || true)"
if [ -z "$PROFILE_TARGET" ] || [ ! -d "$PROFILE_TARGET" ]; then
  fail "system profile broken: /nix/var/nix/profiles/system -> ${PROFILE_TARGET:-unresolvable}"
else
  pass "system profile resolves: $(basename "$PROFILE_TARGET")"
  if [ -n "$CURRENT_TARGET" ] && [ "$PROFILE_TARGET" != "$CURRENT_TARGET" ]; then
    warn "profile != running system — reboot will boot the PROFILE generation. Expected after a fresh deploy; UNEXPECTED after a deploy that exit-4'd (deploy.sh anchoring warning) — re-run nix run .#deploy"
  else
    pass "profile anchored to running system"
  fi
  # Three-way anchor: the ESP default must boot the SAME generation the profile
  # holds. A divergence is the 2026-09-05 class — exit-4 activation skipped the
  # profile/bootloader write, so the reboot would silently boot the older one.
  if [ -n "$DEFAULT_INIT" ] && [ -x "$DEFAULT_INIT" ]; then
    ENTRY_STORE="$(dirname "$DEFAULT_INIT")"
    if [ "$ENTRY_STORE" = "$PROFILE_TARGET" ]; then
      pass "default entry generation = system profile (three-way anchor holds)"
    else
      fail "default entry boots $(basename "$ENTRY_STORE") but profile holds $(basename "$PROFILE_TARGET") — reboot would boot the WRONG generation; re-run nix run .#deploy"
    fi
  fi
fi

# 5. Store/DB consistency of the running closure (catches store drift and a
#    wedged nix-daemon before they surprise the boot-time store population).
echo ""
echo "5. Nix store closure sanity"
if nix path-info -r /run/current-system >/dev/null 2>&1; then
  pass "closure of /run/current-system resolves in the store DB"
else
  fail "nix path-info -r /run/current-system failed — store/DB drift or daemon wedged (restart nix-daemon)"
fi
# A fresh deploy means the reboot boots the PROFILE closure, not the running
# one — audit that closure too whenever they diverge.
if [ -n "${PROFILE_TARGET:-}" ] && [ -n "${CURRENT_TARGET:-}" ] && [ "$PROFILE_TARGET" != "$CURRENT_TARGET" ]; then
  if nix path-info -r "$PROFILE_TARGET" >/dev/null 2>&1; then
    pass "closure of the PROFILE generation (what the reboot boots) resolves"
  else
    fail "profile generation closure does not resolve — the machine would boot into an unresolvable store"
  fi
fi

# 6. Initrd-required devices present NOW. Every fstab mount flagged
#    x-initrd.mount is mounted by stage 1 before journald exists; a device
#    missing right now (cable, enclosure, enumeration) means the reboot hangs
#    in the initrd with zero journal artifacts.
echo ""
echo "6. Initrd-required devices"
INITRD_DEVS=0
while read -r SPEC MOUNTPOINT _; do
  [ -n "$SPEC" ] || continue
  INITRD_DEVS=$((INITRD_DEVS + 1))
  RESOLVED=""
  case "$SPEC" in
  /dev/disk/by-label/* | /dev/disk/by-uuid/* | /dev/*)
    [ -e "$SPEC" ] && RESOLVED="$SPEC"
    ;;
  LABEL=* | UUID=*)
    KIND="${SPEC%%=*}"
    VAL="${SPEC#*=}"
    [ -e "/dev/disk/by-${KIND,,}/${VAL}" ] && RESOLVED="/dev/disk/by-${KIND,,}/${VAL}"
    ;;
  esac
  if [ -n "$RESOLVED" ]; then
    pass "$MOUNTPOINT <- $RESOLVED"
  else
    fail "$MOUNTPOINT device missing right now: $SPEC (stage 1 will wait on this and hang pre-journald)"
  fi
done < <(awk '$0 !~ /^[[:space:]]*#/ && /x-initrd\.mount/ { print $1, $2 }' /etc/fstab 2>/dev/null || true)
[ "$INITRD_DEVS" -gt 0 ] || warn "no x-initrd.mount entries found in /etc/fstab — unexpected for this host (root+ /nix should be initrd-mounted)"

if findmnt -n / >/dev/null 2>&1; then pass "root filesystem mounted"; else fail "root filesystem not mounted"; fi
if findmnt -n "$BOOT_DIR" >/dev/null 2>&1; then pass "ESP mounted at $BOOT_DIR"; else fail "ESP not mounted at $BOOT_DIR"; fi

# 7. BTRFS member health — a MISSING device in any filesystem turns the next
#    mount into a degraded refusal (pool policy: never auto-degraded).
echo ""
echo "7. BTRFS device health"
MISSING_DEVS="$(btrfs filesystem show 2>/dev/null | grep -c 'MISSING' || true)"
if [ "${MISSING_DEVS:-0}" -eq 0 ]; then
  pass "no MISSING btrfs devices"
else
  fail "$MISSING_DEVS btrfs device slot(s) MISSING — mounts may refuse or run degraded"
fi

# 8. Zombie mounts (stale mountinfo after USB flaps answers stat with EIO; a
#    clean shutdown then hangs, which LOOKS like a stuck boot next morning).
echo ""
echo "8. Zombie mount probe"
ZOMBIE=0
while read -r TARGET FSTYPE; do
  case "$FSTYPE" in
  tmpfs | proc | sysfs | devtmpfs | devpts | cgroup* | efivarfs | bpf | fuse* | securityfs | debugfs | tracefs | configfs | pstore | mqueue | hugetlbfs | ramfs | overlay | autofs | binfmt* | nsfs | rpc_pipefs | squashfs | erofs | iso9660) continue ;;
  esac
  if ! timeout 5 stat -f "$TARGET" >/dev/null 2>&1; then
    warn "mount not answering stat: $TARGET ($FSTYPE) — possible zombie (buildcache-class stale mountinfo)"
    ZOMBIE=$((ZOMBIE + 1))
  fi
done < <(findmnt -rn -o TARGET,FSTYPE 2>/dev/null || true)
[ "$ZOMBIE" -eq 0 ] && pass "all real mounts answer stat"

# 9. Quiet-window advisories (never block a reboot, but say why you might wait)
echo ""
echo "9. Quiet-window advisories"
FAILED_UNITS="$(systemctl --failed --no-legend --plain 2>/dev/null | grep -c . || true)"
if [ "${FAILED_UNITS:-0}" -eq 0 ]; then
  pass "no failed units"
else
  warn "$FAILED_UNITS failed unit(s) — harmless for boot itself"
  # Exit-4 predictor (2026-09-09 lesson): a failed unit only trips the NEXT
  # deploy's activation when its unit FILE changes between the booted and the
  # incoming system. Failed-but-unchanged units deploy cleanly (18:35 deploy
  # activated fine with inboxclean-sync failed).
  CHANGED_FAILED=""
  while read -r UNIT; do
    [ -n "$UNIT" ] || continue
    case "$UNIT" in
    *.mount | *.target | *.device) continue ;; # runtime-generated: no unit file to diff
    esac
    B="/run/booted-system/etc/systemd/system/$UNIT"
    C="/run/current-system/etc/systemd/system/$UNIT"
    if [ -e "$C" ] && { [ ! -e "$B" ] || ! cmp -s "$B" "$C"; }; then
      CHANGED_FAILED="$CHANGED_FAILED $UNIT"
    fi
  done < <(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}')
  if [ -n "$CHANGED_FAILED" ]; then
    warn "failed unit(s) with CHANGED unit files:$CHANGED_FAILED — the next deploy will exit-4 over them (deploy.sh reset-failed recovers; fix or acknowledge)"
  else
    pass "no failed unit carries a changed unit file — the next deploy activates cleanly over them"
  fi
fi
for UNIT in btrbk-root.service btrbk-data.service btrbk-pool.service nix-gc.service; do
  if systemctl is-active --quiet "$UNIT" 2>/dev/null; then
    warn "$UNIT is running right now — let it finish (interrupted sends/GC recover, but noisily)"
  fi
done
# Smoke-fail baseline age: how stale is the known-FAIL list the next post-deploy
# smoke gets compared against? Reboot-clearable classes only drop out of it via
# one post-reboot deploy.
# CONTRACT: post-deploy-check writes this to
# ${XDG_STATE_HOME:-$HOME/.local/state}/systemnix/ — XDG_STATE_HOME is unset on
# this box (writer default == this glob). If it is ever set for a user, the
# baseline moves and this glob must follow.
for BASELINE in /home/*/.local/state/systemnix/smoke-fail-baseline.txt; do
  [ -f "$BASELINE" ] || continue
  BASELINE_COUNT="$(grep -c . "$BASELINE" 2>/dev/null || true)"
  BASELINE_AGE_D=$((($(date +%s) - $(stat -c %Y "$BASELINE")) / 86400))
  warn "smoke-fail baseline: ${BASELINE_COUNT:-0} known FAIL(s), ${BASELINE_AGE_D}d old — reboot-clearable classes leave it after the next deploy refreshes it"
done
echo "  (none listed above = quiet window)"

# 10. GC anchoring — an entry can be perfectly intact NOW and still be a
#     stuck-boot-in-waiting: if nothing gc-roots its closure, the next nix-gc
#     (nightly) reaps the store side while the ESP files linger on. Audits the
#     default entry's closure, the boot-rollback ladder pins, and the
#     booted-system gcroot that flips at the next boot.
echo ""
echo "10. GC anchoring"
if [ -n "$DEFAULT_INIT" ] && [ -x "$DEFAULT_INIT" ]; then
  case "$DEFAULT_INIT" in
  /nix/store/*)
    ENTRY_ROOTS="$(nix-store --query --roots "$DEFAULT_INIT" 2>/dev/null | grep -c . || true)"
    if [ "${ENTRY_ROOTS:-0}" -gt 0 ]; then
      pass "default entry closure is gc-rooted ($ENTRY_ROOTS root(s) keep it alive)"
    else
      fail "default entry closure has ZERO gc roots — the next nix-gc would reap it before the reboot; re-run nix run .#deploy to re-anchor"
    fi
    ;;
  *)
    warn "default init is not a /nix/store path — skipping gc-root audit"
    ;;
  esac
else
  warn "no default entry resolved — gc-root audit skipped"
fi
LADDER_DIR=/nix/var/nix/gcroots/boot-rollback-ladder
if [ -d "$LADDER_DIR" ]; then
  LADDER_OK=0
  LADDER_BAD=0
  for PIN in "$LADDER_DIR"/*; do
    [ -e "$PIN" ] || continue
    PIN_TARGET="$(readlink -f "$PIN" 2>/dev/null || true)"
    if [ -n "$PIN_TARGET" ] && [ -d "$PIN_TARGET" ]; then
      LADDER_OK=$((LADDER_OK + 1))
    else
      LADDER_BAD=$((LADDER_BAD + 1))
      warn "dangling ladder pin: $PIN -> ${PIN_TARGET:-unresolvable}"
    fi
  done
  if [ "$LADDER_OK" -gt 0 ]; then
    pass "rollback ladder: $LADDER_OK pin(s) resolve into the store"
  fi
  if [ "$LADDER_BAD" -gt 0 ]; then
    warn "$LADDER_BAD dangling ladder pin(s)"
  fi
else
  echo "  ℹ no boot-rollback-ladder pins present (optional convention)"
fi
if [ -e /nix/var/nix/gcroots/booted-system ]; then
  BOOTED_GCROOT_TARGET="$(readlink -f /nix/var/nix/gcroots/booted-system 2>/dev/null || true)"
  if [ -n "$BOOTED_GCROOT_TARGET" ] && [ -d "$BOOTED_GCROOT_TARGET" ]; then
    pass "booted-system gcroot intact ($(basename "$BOOTED_GCROOT_TARGET")) — flips to the new generation at the next boot"
  else
    warn "booted-system gcroot exists but does not resolve"
  fi
else
  warn "booted-system gcroot missing — running closure anchored only by /run + profiles"
fi
NEXT_GC="$(systemctl show nix-gc.timer --property=NextElapseUSecRealtime --value 2>/dev/null || true)"
if [ -n "$NEXT_GC" ]; then
  echo "  ℹ next nix-gc: $NEXT_GC (rooting audited above)"
fi

# 11. Boot mirror (Samsung 2nd boot disk) — audits the ESP the firmware may
#     boot INSTEAD of /boot. Severity scales with who boots first: when the
#     BootOrder's first entry lives on the mirror partition, mirror problems
#     FAIL the reboot (the machine WILL boot this ESP); otherwise they only
#     WARN (the reboot stays safe via the QLC chain — the mirror is purely
#     additive until `nix run .#boot-mirror-activate` flips the order).
#     Content correctness reduces to a tree-diff against $BOOT_DIR: §1-§3
#     already audited those exact files' kernels/initrds/init= paths.
echo ""
MIRROR_DIR="${MIRROR_DIR:-/boot-mirror}"
echo "11. Boot mirror ($MIRROR_DIR)"
MIRROR_IS_FIRST=0
mirror_issue() {
  if [ "$MIRROR_IS_FIRST" -eq 1 ]; then
    fail "$1"
  else
    warn "$1"
  fi
}
if ! findmnt -n "$MIRROR_DIR" >/dev/null 2>&1; then
  if grep -qs "[[:space:]]${MIRROR_DIR}[[:space:]]" /etc/fstab; then
    warn "$MIRROR_DIR declared in fstab but not mounted — Samsung absent? (reboot falls back to the QLC chain)"
  else
    echo "  ℹ no boot mirror declared — skipping"
  fi
else
  if command -v efibootmgr >/dev/null 2>&1; then
    MIRROR_SRC="$(findmnt -n -o SOURCE "$MIRROR_DIR")"
    MIRROR_PARTUUID="$(lsblk -no PARTUUID "$MIRROR_SRC" 2>/dev/null || true)"
    FIRST_ID="$(efibootmgr 2>/dev/null | awk '/^BootOrder:/ {print $2}' | cut -d, -f1)"
    FIRST_LINE="$(efibootmgr -v 2>/dev/null | grep -E "^Boot${FIRST_ID}\*?" || true)"
    if [ -n "$MIRROR_PARTUUID" ] && [ -n "$FIRST_LINE" ] && echo "$FIRST_LINE" | grep -qiF "$MIRROR_PARTUUID"; then
      MIRROR_IS_FIRST=1
      pass "firmware BootOrder boots the mirror first: $FIRST_ID"
    elif [ -n "$MIRROR_PARTUUID" ]; then
      echo "  ℹ mirror is not first in BootOrder — the QLC chain boots; activate with nix run .#boot-mirror-activate"
    fi
    if [ -n "$MIRROR_PARTUUID" ] &&
      efibootmgr -v 2>/dev/null | grep -iF "$MIRROR_PARTUUID" | grep -qiF 'systemd-bootx64.efi'; then
      pass "mirror EFI boot entry present (systemd-boot loader on the mirror partition)"
    else
      mirror_issue "no EFI boot entry points at the mirror's systemd-boot — firmware cannot pick it (run nix run .#boot-mirror-activate)"
    fi
  else
    warn "efibootmgr unavailable — firmware entry/order not audited"
  fi
  if command -v bootctl >/dev/null 2>&1; then
    if bootctl --esp-path="$MIRROR_DIR" is-installed >/dev/null 2>&1; then
      pass "systemd-boot installed on $MIRROR_DIR"
    else
      mirror_issue "systemd-boot NOT installed on $MIRROR_DIR (systemctl restart boot-mirror-sync)"
    fi
  fi
  # The tree-diff proves parity NOW; the path unit is what restores parity
  # after a gen-install outside deploy.sh. An in-flight sync is waited out
  # first so the diff never reads a half-written mirror.
  MIRROR_PATH_UNIT="${MIRROR_PATH_UNIT:-boot-mirror-sync.path}"
  MIRROR_SVC_UNIT="${MIRROR_SVC_UNIT:-boot-mirror-sync.service}"
  mirror_trigger_probe
  MIRROR_TRIGGER_WAITED=0
  while
    { [ "$MIRROR_VERDICT" = "busy" ] || [ "$MIRROR_VERDICT" = "transitional" ]; } &&
      [ "$MIRROR_TRIGGER_WAITED" -lt 30 ]
  do
    sleep 2
    MIRROR_TRIGGER_WAITED=$((MIRROR_TRIGGER_WAITED + 2))
    mirror_trigger_probe
  done
  case "$MIRROR_VERDICT" in
  ok)
    pass "mirror path trigger armed ($MIRROR_PATH_UNIT active/waiting — a gen-install outside deploy.sh re-syncs)"
    ;;
  deaf)
    mirror_issue "mirror path trigger is DEAF: $MIRROR_PATH_UNIT sits active/running because $MIRROR_SVC_UNIT is parked active (exited) — systemd removes a path unit's watch while its target is active, so this trigger cannot fire until reboot and every gen-install outside deploy.sh leaves the mirror stale. Deploy the nixos-modules fix (sync service without RemainAfterExit); until then run: systemctl restart $MIRROR_SVC_UNIT after ANY gen-install"
    ;;
  busy | transitional)
    warn "mirror sync still in flight after ${MIRROR_TRIGGER_WAITED}s ($MIRROR_SVC_UNIT $MIRROR_SVC_STATE/$MIRROR_SVC_SUB) — trigger state unsettled and the tree-diff below may read a half-written mirror; re-run once it finishes"
    ;;
  *)
    mirror_issue "mirror path trigger is NOT armed: $MIRROR_PATH_UNIT is ${MIRROR_PATH_STATE:-not loaded}/${MIRROR_PATH_SUB} (expected active/waiting) — a gen-install outside deploy.sh will not re-sync the mirror (systemctl status '$MIRROR_PATH_UNIT')"
    ;;
  esac
  if diff -r -x random-seed -x "System Volume Information" "$BOOT_DIR" "$MIRROR_DIR" >/dev/null 2>&1; then
    pass "mirror tree identical to $BOOT_DIR (per-ESP random-seed excluded)"
  else
    mirror_issue "mirror tree DIFFERS from $BOOT_DIR — stale 2nd boot disk (systemctl restart boot-mirror-sync)"
  fi
fi

# 12. Crash-capture contract of the generation the reboot will boot. The
#     crash image is loaded ONCE per boot (kexec -p in postBootCommands) with
#     the BOOTING generation's init baked into its cmdline, so a deploy never
#     reloads it: this reboot is the only moment the capture path changes.
#     Read statically from the loader entry the reboot loads: its kernel
#     options, then the units inside the generation toplevel its init= names.
#     Verdict table: kdump_capture_verdict above (selftest-driven). Until
#     2026-11-25 nothing read it: kexec_crash_loaded read 1 on every check
#     while two panics that day captured nothing.
echo ""
echo "12. Crash-capture contract (generation the reboot boots)"
KDUMP_ENTRY="$(kdump_next_boot_entry "$BOOT_DIR/loader/entries" "$LOADER_CONF" "$DEFAULT_ENTRY")"
if [ -z "$KDUMP_ENTRY" ]; then
  warn "no boot entry resolvable (no single default in §1, no usable loader.conf preferred) - crash-capture contract of the next generation NOT audited"
else
  KDUMP_OPTIONS="$(awk '$1 == "options" { $1 = ""; sub(/^ /, ""); print; exit }' "$KDUMP_ENTRY" 2>/dev/null || true)"
  KDUMP_INIT="$(grep -ao 'init=[^ ]*' "$KDUMP_ENTRY" 2>/dev/null | head -1 | cut -d= -f2- || true)"
  KDUMP_TOPLEVEL="$([ -n "$KDUMP_INIT" ] && dirname "$KDUMP_INIT" || true)"
  KDUMP_GEN="$(basename "${KDUMP_TOPLEVEL:-no-generation}")"
  if [ -z "$KDUMP_OPTIONS" ]; then
    fail "$(basename "$KDUMP_ENTRY") has no readable options line - crash-capture contract of the next generation unauditable"
  elif [ -z "$KDUMP_INIT" ] || [ ! -d "$KDUMP_TOPLEVEL/etc/systemd/system" ]; then
    fail "$(basename "$KDUMP_ENTRY") names no generation on the live store (init=${KDUMP_INIT:-none}; $KDUMP_GEN has no etc/systemd/system) - crash-capture units unauditable (2026-09-07 stuck-boot class)"
  else
    echo "  booting: $(basename "$KDUMP_ENTRY") -> $KDUMP_GEN"
    KDUMP_SYSCTL_TEXT="$(kdump_read_unit "$KDUMP_TOPLEVEL/etc/systemd/system" systemd-sysctl.service)"
    KDUMP_CAPTURE_TEXT="$(kdump_read_unit "$KDUMP_TOPLEVEL/etc/systemd/system" kdump-capture-boot-sysctl.service)"
    KDUMP_SAVE_TEXT="$(kdump_read_unit "$KDUMP_TOPLEVEL/etc/systemd/system" kdump-save.service)"
    KDUMP_DEADMAN_TEXT="$(kdump_read_unit "$KDUMP_TOPLEVEL/etc/systemd/system" kdump-capture-deadman.service)"
    KDUMP_VERDICT="$(kdump_capture_verdict "$KDUMP_OPTIONS" "$KDUMP_SYSCTL_TEXT" "$KDUMP_CAPTURE_TEXT" "$KDUMP_SAVE_TEXT" "$KDUMP_DEADMAN_TEXT")"
    if [ "$KDUMP_VERDICT" = "disabled" ]; then
      pass "kdump disabled in the next generation (no crashkernel= on its options) - capture contract not applicable"
    else
      KDUMP_RESERVATION=""
      read -r -a kdump_opts <<<"$KDUMP_OPTIONS" || true
      for kdump_opt in "${kdump_opts[@]}"; do
        case "$kdump_opt" in
        crashkernel=*) KDUMP_RESERVATION="${kdump_opt#crashkernel=}" ;;
        esac
      done
      read -r -a kdump_legs <<<"$KDUMP_VERDICT" || true
      for kdump_leg in "${kdump_legs[@]}"; do
        case "$kdump_leg" in
        no-post-notifiers)
          fail "$KDUMP_GEN kernel options lack crash_kexec_post_notifiers - with a crash image loaded the kernel kexecs BEFORE its kmsg dump, so the panic text never reaches pstore (modules/nixos/services/kdump-capture-path.nix leg 2)"
          ;;
        no-sysctl-condition)
          if [ -z "$KDUMP_SYSCTL_TEXT" ]; then
            fail "systemd-sysctl.service missing in $KDUMP_GEN - its ConditionPathExists=!/proc/vmcore guard is gone with it: the capture kernel would apply vm.min_free_kbytes=2097152 (a 2 GiB watermark) inside the ${KDUMP_RESERVATION:-512M} capture kernel and OOM-deadlock (leg 1; the 2026-11-25 zero-evidence cuts)"
          else
            fail "systemd-sysctl.service (+ drop-ins) in $KDUMP_GEN lacks ConditionPathExists=!/proc/vmcore - the capture kernel would apply vm.min_free_kbytes=2097152 (a 2 GiB watermark) inside the ${KDUMP_RESERVATION:-512M} capture kernel and OOM-deadlock (leg 1; the 2026-11-25 zero-evidence cuts)"
          fi
          ;;
        no-capture-sysctl-unit)
          if [ -z "$KDUMP_CAPTURE_TEXT" ]; then
            fail "kdump-capture-boot-sysctl.service missing in $KDUMP_GEN - the capture kernel keeps kernel.panic=0: a capture boot that panics itself never reboots on its own, only the hardware watchdog ends it (leg 1)"
          else
            fail "kdump-capture-boot-sysctl.service in $KDUMP_GEN lacks ConditionPathExists=/proc/vmcore - it is no longer selected for the capture boot and would also run in the normal one (leg 1)"
          fi
          ;;
        no-save-unit)
          if [ -z "$KDUMP_SAVE_TEXT" ]; then
            fail "kdump-save.service missing in $KDUMP_GEN - nothing writes /var/crash/<ts>/vmcore-dmesg.txt: a captured panic leaves no evidence"
          else
            fail "kdump-save.service in $KDUMP_GEN lacks ConditionPathExists=/proc/vmcore - nothing selects it for the capture boot, so the vmcore-dmesg evidence is never written"
          fi
          ;;
        save-not-early)
          fail "kdump-save.service in $KDUMP_GEN is no longer wanted by and ordered before local-fs.target - a capture boot whose mount chain fails never reaches the save (freeze #68, 2026-12-02: emergency mode until the power button)"
          ;;
        save-stops-on-isolate)
          fail "kdump-save.service in $KDUMP_GEN lacks DefaultDependencies=no or IgnoreOnIsolate=yes - an emergency isolation of the capture boot stops the save before it writes the dump"
          ;;
        no-deadman-unit)
          fail "kdump-capture-deadman.service missing in $KDUMP_GEN - nothing returns a capture boot that cannot save its dump: PID1 keeps petting the hardware watchdog from a rescue or emergency shell (freeze #68 sat 612 s in emergency mode)"
          ;;
        deadman-condition)
          fail "kdump-capture-deadman.service in $KDUMP_GEN lacks ConditionPathExists=/proc/vmcore - it would also run in a NORMAL boot and reboot it"
          ;;
        deadman-stops-on-isolate)
          fail "kdump-capture-deadman.service in $KDUMP_GEN lacks DefaultDependencies=no or IgnoreOnIsolate=yes - an emergency isolation of the capture boot stops the one unit that must return the box"
          ;;
        esac
      done
      if [ "$KDUMP_VERDICT" = "ok" ]; then
        pass "kdump capture contract holds in $KDUMP_GEN (crash_kexec_post_notifiers, systemd-sysctl conditioned on !/proc/vmcore, capture-sysctl + save units conditioned on /proc/vmcore, save before local-fs.target, deadman present; both survive an emergency isolation)"
      fi
      # Advisory: the RUNNING kernel keeps the pre-fix path until this reboot.
      # Said only when the next generation really carries the fix - otherwise
      # "the reboot fixes it" would be false (the FAIL above owns that case).
      if [ -r /proc/cmdline ]; then
        case " $(cat /proc/cmdline 2>/dev/null || true) " in
        *" crash_kexec_post_notifiers "*)
          pass "running kernel already carries crash_kexec_post_notifiers"
          ;;
        *)
          case "$KDUMP_VERDICT" in
          *no-post-notifiers*) ;;
          *)
            warn "running kernel lacks crash_kexec_post_notifiers - this boot still runs the pre-fix capture path (a panic's text never reaches pstore); the reboot loads the next generation's crash image and fixes it"
            ;;
          esac
          ;;
        esac
      fi
    fi
  fi
fi

# 13. Boot assessment (systemd-boot counting + bless timing) — the
#     auto-rollback contract (tries=3) is only real when BOTH hold:
#     (a) a fresh entry carries a +tries counter, and (b) bless-boot runs at
#     END of boot (after multi-user), not ~11s in via the generator's
#     basic.target wiring (the 2026-10-28 boot-chain review found the
#     blessing early and the rollback consequently neutered). A suffix-less
#     newest entry is benign ONLY when the previous boot provably blessed
#     late; a bless BEFORE multi-user is a live regression and BLOCKS.
echo ""
echo "13. Boot assessment (counting + bless timing)"
prev_boot_monotonic() {
  # First monotonic timestamp (seconds) of the previous boot's line matching $1.
  # Drain journalctl into a variable first: a grep -m1/head pipeline SIGPIPEs
  # journalctl mid-write and, under `set -o pipefail`, kills the whole audit
  # (exit 141) — this leg never ran live because the SC2012 shellcheck leg
  # blocked the build until 2026-11-02.
  local pattern="$1"
  local out
  out="$(journalctl -b -1 -q --no-pager -o short-monotonic _PID=1 2>/dev/null || true)"
  awk -v pat="$pattern" 'index($0, pat) { if (match($0, /[0-9]+(\.[0-9]+)?/)) print substr($0, RSTART, RLENGTH); exit }' <<<"$out"
}
NEWEST_ENTRY="$(find "$BOOT_DIR/loader/entries" -maxdepth 1 -name 'nixos-*.conf' -type f -printf '%T@ %p\n' 2>/dev/null | sort -rn | head -1 | cut -d' ' -f2- || true)"
BLESS_TS="$(prev_boot_monotonic 'Starting Mark the Current Boot Loader Entry as Good')"
MULTI_TS="$(prev_boot_monotonic 'Reached target Multi-User System')"
if [ -n "$NEWEST_ENTRY" ] && echo "$NEWEST_ENTRY" | grep -qE '\+[0-9]+(-[0-9]+)?\.conf$'; then
  pass "newest entry carries a boot counter ($(basename "$NEWEST_ENTRY")) — auto-rollback armed"
elif [ -z "$MULTI_TS" ]; then
  warn "newest entry has no +tries suffix and no previous-boot multi-user journal evidence — counting state unverified (first boot after install? fixture run?)"
elif [ -z "$BLESS_TS" ]; then
  warn "newest entry has no +tries suffix and the previous boot never started bless-boot — verify boot counting installs suffixes on the next deploy"
elif awk -v b="$BLESS_TS" -v m="$MULTI_TS" 'BEGIN { exit !(b > m) }'; then
  pass "previous boot blessed AFTER multi-user (end-of-boot contract holds); newest entry already blessed — counter re-arms on the next deploy's fresh entry"
else
  fail "previous boot blessed BEFORE multi-user reached (${BLESS_TS}s < ${MULTI_TS}s) — the booted generation predates the 2026-10-28 boot-complete drop-in, so the tries counter is being stripped ~11s in and the auto-rollback is neutered; deploy the current tree before rebooting"
fi

# 14. Mount points of the generation the reboot boots — a SYMLINK at a mount
#     point is the 2026-11-30/12-01 emergency-boot class (nine boots of
#     evo-x2): Home Manager symlinks sat at the retired go-cache automount
#     paths, systemd refused them ("Mount path ... is not canonical (contains
#     a symlink)"), local-fs.target failed and no Desktop ever appeared. A
#     mount without `nofail` (or, with x-systemd.automount, its automount
#     unit) is Required by local-fs.target, so a symlink there BLOCKS; with
#     `nofail` it only costs the mount. Read from the generation the reboot
#     actually boots (§12's entry), so a stale symlink under an old
#     generation is caught before it is too late.
echo ""
echo "14. Mount points of the generation the reboot boots"
REBOOT_FSTAB=""
if [ -n "${KDUMP_TOPLEVEL:-}" ] && [ -f "$KDUMP_TOPLEVEL/etc/fstab" ]; then
  REBOOT_FSTAB="$KDUMP_TOPLEVEL/etc/fstab"
elif [ -n "${PROFILE_TARGET:-}" ] && [ -f "$PROFILE_TARGET/etc/fstab" ]; then
  REBOOT_FSTAB="$PROFILE_TARGET/etc/fstab"
elif [ -f /etc/fstab ]; then
  REBOOT_FSTAB=/etc/fstab
fi
if [ -z "$REBOOT_FSTAB" ]; then
  warn "no fstab of the next generation readable — mount points not audited"
else
  echo "  reading: $REBOOT_FSTAB"
  REQUIRED_MOUNTS=""
  while read -r SPEC MOUNTPOINT FSTYPE OPTS _; do
    [ -n "${MOUNTPOINT:-}" ] || continue
    case "$SPEC" in
    \#*) continue ;;
    esac
    MOUNT_VERDICT="$(fstab_mount_verdict "$MOUNTPOINT" "${OPTS:-}")"
    if [ "$MOUNT_VERDICT" = "required" ]; then
      REQUIRED_MOUNTS="$REQUIRED_MOUNTS $MOUNTPOINT"
    fi
    if [ -L "$MOUNTPOINT" ]; then
      case "$MOUNT_VERDICT" in
      required)
        fail "symlink at REQUIRED mount point $MOUNTPOINT — systemd refuses to mount there at boot, local-fs.target fails and the boot ends in emergency mode with no Desktop (2026-11-30/12-01: nine boots). Remove the symlink, or deploy a generation whose fstab no longer declares the mount, before rebooting"
        ;;
      *)
        warn "symlink at boot-optional mount point $MOUNTPOINT — the mount is lost at boot, the boot itself is not"
        ;;
      esac
    fi
  done < <(awk '$0 !~ /^[[:space:]]*#/ && NF >= 4 { print $1, $2, $3, $4 }' "$REBOOT_FSTAB" 2>/dev/null || true)
  if [ -n "$REQUIRED_MOUNTS" ]; then
    warn "REQUIRED mount(s) in the next generation (one failed mount = emergency mode):$REQUIRED_MOUNTS — a generation built with mount-boot-safety-audit carries none outside the boot chain"
  else
    pass "every non-boot-critical mount of the next generation is boot-optional (nofail), none carries a symlink"
  fi
fi

echo ""
echo "=== Summary: $PASS passed, $WARN warnings, $FAIL failed ==="
if [ "$FAIL" -gt 0 ]; then
  echo "❌ REBOOT BLOCKED — fix the ✗ items above first"
  exit 1
elif [ "$WARN" -gt 0 ]; then
  echo "⚠ SAFE TO REBOOT with notes above"
else
  echo "✅ SAFE TO REBOOT"
fi
echo "If it still hangs: PHOTO the last console line (pre-journald hangs leave zero artifacts),"
echo "wait 15 min before calling it stuck, and do not pick menu entries — the default is the verified one."
