#!/usr/bin/env bash
# Run flake checks on broadwell, the Latitude E5450 laptop, instead of here.
# evo-x2's IO storms defer their own checks (a VM test put off for a storm is
# an unproven change, 2026-12-20). The laptop is a calm machine: two cores,
# its own disk, KVM in the nix sandbox (proven 2026-12-28: a sandboxed build
# there lists /dev/kvm), and the nix daemon's build cap of the runner module
# (platforms/nixos/broadwell/forgejo-runner.nix). So a check runs there, by
# the recipe of the deploy app: the flake and every input of its lock are
# copied there first (inputs that need credentials are read here, not fetched
# there), and each check is built FROM THE ARCHIVED STORE PATH, never from a
# scratch copy (a scratch copy evaluates while the inputs are in the laptop's
# store, and its nix-gc removes them). Each check runs in a unit of its own
# there: a dropped ssh does not end it, and the unit holds the source and the
# inputs with garbage-collector roots until it ends, whatever way it ends.
#
# What this script does not do: judge pressure there, or here. A check that
# outgrows the laptop (the daemon's cap kills its build, the unit's own cap
# ends an evaluation past 6 GB) fails there with that in its log, and that is
# the answer: such a check stays on evo-x2.
set -euo pipefail

usage() {
  cat <<'EOF'
usage: nix run .#check-on-broadwell -- [options] <check> [check ...]

  Runs each named check of a flake (checks.x86_64-linux.<check>) on broadwell
  and streams its log here. The flake and the inputs of its lock are copied
  there first; nothing is changed on this host.

  options:
    --flake DIR         the flake to check (default: the current directory)
    --timeout SECONDS   how long one check may run there (default 14400)
    --detach            start each check there and return at once: prints how
                        to follow its log and read its verdict
    --target USER@HOST  where broadwell is (default root@192.168.1.47, its
                        lanAddress); BROADWELL_TARGET overrides the default

Exit codes: 0 every check built there; 1 refused here, or broadwell was not
reached, or a check failed there (its log says which); 2 the arguments.

A check that names no output of the flake, or that outgrows the laptop, fails
there as it fails here: the laptop is a second machine, not a smaller
timeout.
EOF
}

die() {
  echo "✗ $*" >&2
  exit 1
}

# A value as one shell word for a command that runs there.
quote() {
  local value=${1//\'/\'\\\'\'}
  printf "'%s'" "$value"
}

# Every login: no prompt, a bounded connect, and a bounded wait for a machine
# that stops answering halfway (60 s without a reply end the login with 255).
ssh_options=(-o BatchMode=yes -o ConnectTimeout=10 -o ServerAliveInterval=10 -o ServerAliveCountMax=6)

flake=.
timeout=14400
detach=false
target="${BROADWELL_TARGET:-root@192.168.1.47}"
checks=()
while (($#)); do
  case "$1" in
  --flake | --timeout | --target)
    [ -n "${2:-}" ] || {
      usage >&2
      echo "✗ $1 needs a value" >&2
      exit 2
    }
    case "$1" in
    --flake) flake=$2 ;;
    --timeout)
      [[ $2 =~ ^[1-9][0-9]*$ ]] || {
        usage >&2
        echo "✗ --timeout takes a number of seconds, not '$2'" >&2
        exit 2
      }
      timeout=$2
      ;;
    --target) target=$2 ;;
    esac
    shift 2
    ;;
  --detach)
    detach=true
    shift
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  -*)
    usage >&2
    echo "✗ unknown option '$1'" >&2
    exit 2
    ;;
  *)
    checks+=("$1")
    shift
    ;;
  esac
done
if ((${#checks[@]} == 0)); then
  usage >&2
  exit 2
fi
[ -f "$flake/flake.nix" ] || die "'$flake' is not a flake (no flake.nix there); nothing was run"
for check in "${checks[@]}"; do
  # A check's name becomes part of a file name and of a unit's name there:
  # no slash, and never two dots in a row.
  [[ $check =~ ^[A-Za-z0-9_][A-Za-z0-9._-]*$ ]] && [[ $check != *..* ]] ||
    die "'$check' is not a check's name under checks.x86_64-linux (letters, digits, dots, underscores and hyphens); nothing was run"
done

# 1. The laptop answers. Without it nothing is copied and nothing is started.
if ! ssh "${ssh_options[@]}" "$target" true 2>/dev/null; then
  die "broadwell does not answer at ${target} (off, asleep or off the LAN); nothing was run. Its Gatus check pages for that; bring it back and run again"
fi

# 2. The flake and its inputs, as store paths on the laptop. The JSON names
# the flake's path and each input's. The copy is tried three times: the
# auto-commit daemon rewrites the tree as it commits (its hooks trim staged
# files), and a copy that starts before and ends after that reads two trees
# under one revision, which nix refuses with a narHash mismatch; a quiet tree
# answers.
echo "--- copying the flake and its inputs to broadwell"
archive=""
copy_err="$(mktemp "${TMPDIR:-/tmp}/check-on-broadwell.XXXXXX")"
trap 'rm -f "$copy_err"' EXIT
for attempt in 1 2 3; do
  if archive="$(nix flake archive --to "ssh://${target}" --json "$flake" 2>"$copy_err")"; then
    break
  fi
  if [ "$attempt" -eq 3 ]; then
    cat "$copy_err" >&2
    die "the flake and its inputs could not be copied to ${target} (three tries); nothing was run"
  fi
  sleep 10
done
source="$(jq -r '.path // empty' <<<"$archive")"
[ -n "$source" ] || die "nix flake archive named no store path for the flake; nothing was run"
inputs=()
while IFS=$'\t' read -r name path; do
  [ -n "$name" ] && [ -n "$path" ] || continue
  inputs+=("${name}"$'\t'"${path}")
done < <(jq -r '.inputs // {} | to_entries[] | select(.value.path != null) | [.key, .value.path] | @tsv' <<<"$archive")

# 3. One unit per check. The script each unit runs is written there first (a
# unit takes no stdin), then the unit is started; unless --detach, the log
# streams back and the exit code is the check's.
failed=0
started=0
for check in "${checks[@]}"; do
  unit="check-${check}"
  roots="/nix/var/nix/gcroots/check-on-broadwell/${unit}"
  script="/run/check-on-broadwell/${unit}.sh"
  body="set -u
# A unit's PATH is not the system's, and NixOS has no /bin.
export PATH=/run/current-system/sw/bin:/usr/local/bin:/usr/bin:/bin
# The source and every input, held for as long as this check runs.
mkdir -p $(quote "$roots")
ln -sfn $(quote "$source") $(quote "${roots}/source")"
  for entry in "${inputs[@]}"; do
    name="${entry%%$'\t'*}"
    body+=$'\n'"ln -sfn $(quote "${entry#*$'\t'}") $(quote "${roots}/input-${name//\//-}")"
  done
  body+=$'\n''rc=0
nix build --no-link --print-out-paths --print-build-logs '"$(quote "${source}#checks.x86_64-linux.${check}")"'|| rc=$?
rm -rf '"$(quote "$roots")"$'\n'"rm -- \"\$0\""
$'\n'"exit \"\$rc\""
  echo "--- ${check}: ${source}#checks.x86_64-linux.${check} on broadwell, as ${unit}"
  printf '%s\n' "$body" |
    # shellcheck disable=SC2029  # the paths are this host's words, quoted here for the laptop
    ssh "${ssh_options[@]}" "$target" "mkdir -p /run/check-on-broadwell && cat > $(quote "$script")" ||
    die "broadwell could not be reached to write ${script}; nothing was started for ${check}"
  run_flags=(--collect --quiet)
  if [ "$detach" = true ]; then run_flags+=(--no-block); else run_flags+=(--wait --pipe); fi
  unit_rc=0
  # shellcheck disable=SC2029  # the unit's name, bounds and paths are this host's words too
  ssh "${ssh_options[@]}" "$target" \
    "systemd-run ${run_flags[*]} --unit=$(quote "$unit") -p RuntimeMaxSec=${timeout} -p MemoryMax=6G $(quote /run/current-system/sw/bin/bash) $(quote "$script")" || unit_rc=$?
  started=$((started + 1))
  if [ "$detach" = true ]; then
    if [ "$unit_rc" -eq 0 ]; then
      echo "started ${check} on broadwell"
      echo "    follow its log:   ssh ${target} journalctl -u ${unit} -f"
      echo "    read its verdict: the last lines of that log (the unit is unloaded once it ended)"
    else
      failed=$((failed + 1))
      echo "✗ ${check} could not be started on broadwell (exit code ${unit_rc}): a unit named ${unit} may still run there: ssh ${target} journalctl -u ${unit} -n 5"
    fi
  elif [ "$unit_rc" -eq 0 ]; then
    echo "✓ ${check} built on broadwell"
  elif [ "$unit_rc" -eq 255 ]; then
    failed=$((failed + 1))
    echo "✗ ${check}: the connection to broadwell ended before the check did (ssh exit code 255). The unit runs on there: ssh ${target} journalctl -u ${unit} -f"
  else
    failed=$((failed + 1))
    echo "✗ ${check} failed on broadwell (exit code ${unit_rc}); its whole log again: ssh ${target} journalctl -u ${unit}"
  fi
done
echo "--- ${started} started on broadwell, ${failed} failed"
[ "$failed" -eq 0 ]
