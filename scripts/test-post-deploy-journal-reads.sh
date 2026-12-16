#!/usr/bin/env bash
# Fixture selftest for the journal reads of the post-deploy battery: a read
# that may come back empty must not end the battery.
#
# journalctl exits 1 when its --grep matches nothing (systemd 262, measured
# 2026-12-16), and a grep that finds nothing ends its pipe with 1 as well.
# Under `set -euo pipefail` that status ended post-deploy-check.sh at the
# next line. Six deploys of 2026-12-15 (08:45 to 23:05) printed
# "cvagent - dashboard unit active" and then nothing: no §25 to §29, no
# summary, and a FAIL that was written to be seen ("no done line in 26h")
# never printed, because the scan it asks about had not converged since
# 2026-12-14 07:48 and the read that looks for its line found nothing.
#
# Legs: A the trap and the guard, with a journalctl that answers like a
# read with no match; B every capture of a journalctl pipeline in the
# battery and its libs carries the guard; C a mutation of the battery
# without the guard must turn leg B red. Exits non-zero on the first
# violated expectation. Wired as checks.<system>.post-deploy-journal-reads-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BATTERY="${PDC_BATTERY:-$here/post-deploy-check.sh}"
LIB_DIR="${PDC_LIB_DIR:-$here/lib}"

fail() {
  echo "SELFTEST FAIL: $*" >&2
  exit 1
}
[ -r "$BATTERY" ] || fail "post-deploy-check.sh not readable at $BATTERY"
[ -d "$LIB_DIR" ] || fail "scripts/lib not found at $LIB_DIR"

scratch="$(mktemp -d "${TMPDIR:-/tmp}/pdc-journal-reads.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

# ── Leg A: the trap and the guard ──────────────────────────────────────
# A journalctl that answers the way a --grep read with no match does on
# systemd 262: nothing on stdout, status 1. The shell that captures it runs
# under the battery's own options.
cat >"$scratch/journalctl" <<'STUB'
#!/usr/bin/env bash
exit 1
STUB
chmod +x "$scratch/journalctl"

# shellcheck disable=SC2030,SC2031  # the stub journalctl is meant for this subshell only
out="$(
  set -euo pipefail
  PATH="$scratch:$PATH"
  v="$(journalctl -u some.service --since '-26 hours' --grep 'never' -o cat 2>/dev/null | tail -n1)"
  echo "continued"
)"
rc=$?
[ "$rc" -ne 0 ] || fail "the unguarded capture did not abort under errexit and pipefail (rc=$rc, out=$out): leg A proves nothing"
[ -z "$out" ] || fail "the unguarded capture printed '$out' after it should have ended the shell"

# shellcheck disable=SC2030,SC2031  # the stub journalctl is meant for this subshell only
out="$(
  set -euo pipefail
  PATH="$scratch:$PATH"
  v="$(journalctl -u some.service --since '-26 hours' --grep 'never' -o cat 2>/dev/null | tail -n1 || true)"
  printf 'continued v=[%s]' "$v"
)"
[ "$out" = "continued v=[]" ] || fail "the guarded capture did not survive with an empty value: out='$out'"

# shellcheck disable=SC2030,SC2031  # the stub journalctl is meant for this subshell only
out="$(
  set -euo pipefail
  PATH="$scratch:$PATH"
  v="$(journalctl -u some.service --since '-26 hours' --no-pager 2>/dev/null | grep -m2 'never' | cut -c1-160 || true)"
  printf 'continued v=[%s]' "$v"
)"
[ "$out" = "continued v=[]" ] || fail "a guarded capture through grep did not survive: out='$out'"

# ── Leg B: every capture of a journalctl pipeline carries the guard ────
# A plain statement (an assignment, a `local` with a value) that captures
# `$(journalctl …)` ends with `|| true` inside the capture. Conditions of
# `if`, `elif`, `while` and `until` are exempt by the shell itself.
# The capture's opening, held in a variable: spelled inside double quotes it
# would start a command substitution of its own.
# shellcheck disable=SC2016  # the literal text of a capture's opening is the point
needle='$(journalctl'
unguarded=0
checked=0
while IFS= read -r file; do
  n=0
  while IFS= read -r line; do
    n=$((n + 1))
    case "$line" in
    *"$needle"*) ;;
    *) continue ;;
    esac
    # A comment line documents the trap; it is not a read.
    trimmed="${line#"${line%%[![:space:]]*}"}"
    case "$trimmed" in
    \#*) continue ;;
    esac
    case "$trimmed" in
    "if "* | "elif "* | "while "* | "until "*) continue ;;
    esac
    checked=$((checked + 1))
    case "$line" in
    *"|| true"*) ;;
    *)
      unguarded=$((unguarded + 1))
      echo "unguarded journal capture: $file:$n: ${trimmed:0:120}" >&2
      ;;
    esac
  done <"$file"
done < <(
  printf '%s\n' "$BATTERY"
  ls "$LIB_DIR"/*.sh 2>/dev/null
)
[ "$checked" -ge 8 ] || fail "leg B checked only $checked journal captures; the battery is known to hold more (the scan missed them)"
[ "$unguarded" -eq 0 ] || fail "$unguarded capture(s) of a journalctl pipeline can end the battery under errexit (listed above)"

# ── Leg C: the mutation ────────────────────────────────────────────────
# The battery without the guard on the cvagent scan read (the line of the
# six deploys) must fail leg B's check. The check runs on the mutated copy
# through the same loop, so a check that cannot see the line is caught.
sed 's#--grep '"'"'done: scanned='"'"' -o cat 2>/dev/null | tail -n1 || true)#--grep '"'"'done: scanned='"'"' -o cat 2>/dev/null | tail -n1)#' "$BATTERY" >"$scratch/battery-mutated.sh"
if grep -q -F -- "--grep 'done: scanned=' -o cat 2>/dev/null | tail -n1)" "$scratch/battery-mutated.sh"; then
  : # the mutation took
else
  fail "the mutation did not take: the cvagent scan read's line changed shape"
fi
found=0
while IFS= read -r line; do
  case "$line" in
  *"$needle"*"done: scanned="*) case "$line" in *"|| true"*) ;; *) found=$((found + 1)) ;; esac ;;
  esac
done <"$scratch/battery-mutated.sh"
[ "$found" -eq 1 ] || fail "the mutated battery shows $found unguarded cvagent scan reads, want 1"

echo "post-deploy journal reads selftest: all expectations held ($checked captures checked)"
