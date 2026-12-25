#!/usr/bin/env bash
# Fixture selftest for scripts/lib/hydra-probe.sh (post-deploy §30): the
# Hydra server, its queue runner, the evaluator's journal and mount
# namespace, the gauges file and the database dump. The first night of the
# service passed with a jobset that failed every evaluation and nothing
# looked at it, and its first dump run left two empty files behind, so
# every one of those shapes is a fixture here and must come out as the
# verdict the battery needs. Exits non-zero on the first violated
# expectation. Wired as checks.<system>.post-deploy-hydra-selftest.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB="${HY_LIB:-$here/lib/hydra-probe.sh}"
SCRIPT="$here/post-deploy-check.sh"
LOADER="$here/lib/integration-manifest-loader.sh"

fail() {
  echo "SELFTEST FAIL: $*" >&2
  exit 1
}

VERDICTS=()
report_pass() { VERDICTS+=("PASS $*"); }
report_warn() { VERDICTS+=("WARN $*"); }
report_fail() { VERDICTS+=("FAIL $*"); }
report_skip() { VERDICTS+=("SKIP $*"); }
record_fail() { :; }
unit_enabled() { return 1; }

scratch="$(mktemp -d "${TMPDIR:-/tmp}/hydra-probe-selftest.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
NOW=1800000000

load_lib() {
  # shellcheck source=/dev/null disable=SC1091
  source "$1"
}

# gauges_of <lib> <gauges file> — the pure table, one line each.
gauges_of() {
  (
    load_lib "$1"
    hydra_gauges_verdicts "$2" "$NOW"
  )
}

# dump_of <lib> <dir> <enabled> — the pure table, one line.
dump_of() {
  (
    load_lib "$1"
    hydra_dump_verdicts "$2" "$NOW" "$3"
  )
}

# count_with <lib> <journal text>
count_with() {
  (
    load_lib "$1"
    hydra_evaluator_failure_count "$2"
  )
}

# expect_lines <description> <output> <line>...
expect_lines() {
  local desc="$1" got="$2"
  shift 2
  local -a want=("$@")
  local -a have
  mapfile -t have <<<"$got"
  [ "${#have[@]}" -eq "${#want[@]}" ] || fail "$desc: expected ${#want[@]} lines, got ${#have[@]}: $(printf '[%s] ' "${have[@]}")"
  local i
  for i in "${!want[@]}"; do
    [[ ${have[$i]} == "${want[$i]}"* ]] || fail "$desc: line $((i + 1)) is '${have[$i]}', want a line starting with '${want[$i]}'"
  done
}

# write_gauges <path> <stamp> <jobsets with error> [unfinished]
#   [store free percent] [floor percent]
# The two builder gauges are written only when named: a file without them
# stands for a collector older than the gauges.
write_gauges() {
  {
    echo "# HELP hydra_metrics_published_unix When the collector last read every gauge above."
    echo "# TYPE hydra_metrics_published_unix gauge"
    echo "hydra_metrics_published_unix $2"
    echo "# TYPE hydra_jobsets_with_error gauge"
    echo "hydra_jobsets_with_error $3"
    echo "# TYPE hydra_builds_unfinished gauge"
    echo "hydra_builds_unfinished ${4:-0}"
    echo "# TYPE hydra_queue_runner_rest_up gauge"
    echo "hydra_queue_runner_rest_up 1"
    if [ "$#" -gt 4 ]; then
      echo "# TYPE hydra_builder_store_free_percent gauge"
      echo "hydra_builder_store_free_percent ${5:-}"
      echo "# TYPE hydra_builder_store_free_floor_percent gauge"
      echo "hydra_builder_store_free_floor_percent ${6:-}"
    fi
  } >"$1"
}

# ── The gauges verdict table ──────────────────────────────────────────
# 1. no file: the collector never published.
expect_lines "missing gauges file" "$(gauges_of "$LIB" "$scratch/not-there")" \
  "FAIL	Hydra gauges - no file at $scratch/not-there: the collector never published"

# 2. a file without the stamp says nothing about now: no verdict of its
#    content follows (a jobset error in it would be an old reading).
{
  echo "hydra_jobsets_with_error 3"
  echo "hydra_queue_runner_rest_up 1"
} >"$scratch/no-stamp"
expect_lines "file without stamp" "$(gauges_of "$LIB" "$scratch/no-stamp")" \
  "FAIL	Hydra gauges - $scratch/no-stamp carries no hydra_metrics_published_unix"

# 3. a stale stamp: the collector stopped, node_exporter serves the file.
write_gauges "$scratch/stale" $((NOW - 1000)) 1
expect_lines "stale stamp" "$(gauges_of "$LIB" "$scratch/stale")" \
  "FAIL	Hydra gauges - 1000s old, past the 900s budget: the collector stopped publishing"

# 4. fresh and healthy.
write_gauges "$scratch/healthy" $((NOW - 30)) 0
expect_lines "healthy gauges" "$(gauges_of "$LIB" "$scratch/healthy")" \
  "PASS	Hydra gauges - 30s old (budget 900s)" \
  "PASS	Hydra jobsets - none in error"

# 5. the first night: a jobset whose evaluation fails on every attempt.
write_gauges "$scratch/errored" $((NOW - 30)) 1 2
expect_lines "jobset error" "$(gauges_of "$LIB" "$scratch/errored")" \
  "PASS	Hydra gauges - 30s old" \
  "FAIL	Hydra jobsets - 1 whose last evaluation failed" \
  "SKIP	Hydra builds - 2 unfinished"

# 5b. the same count, named: the collector's hydra_jobset_error series
#     gives each jobset and its message (until 2026-12-20 the count alone
#     sent the reader to the web interface for the name). A file without
#     the series says that it named none.
write_gauges "$scratch/named" $((NOW - 30)) 2 0
{
  echo 'hydra_jobset_error{name="flakes:paperless-facts",message="evaluation failed with exit status 1: cannot fetch GitHub repository"} 1'
  echo 'hydra_jobset_error{name="flakes:cv",message="attribute \"x\" missing"} 1'
} >>"$scratch/named"
expect_lines "jobsets named" "$(gauges_of "$LIB" "$scratch/named")" \
  "PASS	Hydra gauges - 30s old (budget 900s)" \
  "FAIL	Hydra jobsets - 2 whose last evaluation failed: flakes:paperless-facts (evaluation failed with exit status 1: cannot fetch GitHub repository); flakes:cv (attribute \"x\" missing): a repository that cannot be fetched"

write_gauges "$scratch/unnamed" $((NOW - 30)) 1 0
expect_lines "jobsets not named" "$(gauges_of "$LIB" "$scratch/unnamed")" \
  "PASS	Hydra gauges - 30s old (budget 900s)" \
  "FAIL	Hydra jobsets - 1 whose last evaluation failed (the collector named none: the file carries no hydra_jobset_error series): a repository that cannot be fetched"

# 6. the age boundary: the budget itself passes, one second past it fails,
#    and a stamp from the future is not a fresh reading either.
write_gauges "$scratch/edge" $((NOW - 900)) 0
expect_lines "age equals the budget" "$(gauges_of "$LIB" "$scratch/edge")" \
  "PASS	Hydra gauges - 900s old (budget 900s)" \
  "PASS	Hydra jobsets - none in error"
write_gauges "$scratch/past" $((NOW - 901)) 0
expect_lines "one second past the budget" "$(gauges_of "$LIB" "$scratch/past")" \
  "FAIL	Hydra gauges - 901s old"
write_gauges "$scratch/future" $((NOW + 120)) 0
expect_lines "stamp from the future" "$(gauges_of "$LIB" "$scratch/future")" \
  "FAIL	Hydra gauges - -120s old"

# 7. a jobset gauge that is not a number is a FAIL, never a silent zero.
{
  echo "hydra_metrics_published_unix $((NOW - 30))"
  echo "hydra_jobsets_with_error seven"
} >"$scratch/nan"
expect_lines "jobset gauge not a number" "$(gauges_of "$LIB" "$scratch/nan")" \
  "PASS	Hydra gauges - 30s old" \
  "FAIL	Hydra gauges - hydra_jobsets_with_error reads seven, not a number"

# 8. the second night: the builder schedules nothing while the store is
#    under its floor, and says so nowhere. The gauges carry both numbers
#    as the live host read them on 2026-12-19 (7.55 of 928 GB free,
#    upstream's floor of 10 still set).
write_gauges "$scratch/floor-under" $((NOW - 30)) 0 7 7.55 10
expect_lines "store under the builder's floor" "$(gauges_of "$LIB" "$scratch/floor-under")" \
  "PASS	Hydra gauges - 30s old (budget 900s)" \
  "PASS	Hydra jobsets - none in error" \
  "FAIL	Hydra builder - the store has 7.55% free, under the builder floor of 10%" \
  "SKIP	Hydra builds - 7 unfinished"

# 9. the same store with this host's floor of 3: the builder schedules.
write_gauges "$scratch/floor-above" $((NOW - 30)) 0 0 7.55 3
expect_lines "store above the builder's floor" "$(gauges_of "$LIB" "$scratch/floor-above")" \
  "PASS	Hydra gauges - 30s old (budget 900s)" \
  "PASS	Hydra jobsets - none in error" \
  "PASS	Hydra builder - the store has 7.55% free (floor 3%)"

# 10. exactly on the floor the builder still schedules: it refuses below.
write_gauges "$scratch/floor-edge" $((NOW - 30)) 0 0 3.00 3
expect_lines "store exactly on the floor" "$(gauges_of "$LIB" "$scratch/floor-edge")" \
  "PASS	Hydra gauges - 30s old (budget 900s)" \
  "PASS	Hydra jobsets - none in error" \
  "PASS	Hydra builder - the store has 3.00% free (floor 3%)"

# 11. one of the two gauges alone, or one that is not a number, is a FAIL,
#     never a silent pass.
write_gauges "$scratch/floor-half" $((NOW - 30)) 0 0 7.55 ""
expect_lines "floor gauge missing" "$(gauges_of "$LIB" "$scratch/floor-half")" \
  "PASS	Hydra gauges - 30s old (budget 900s)" \
  "PASS	Hydra jobsets - none in error" \
  "FAIL	Hydra builder - the gauges read free space 7.55 and floor nothing, not two numbers"
write_gauges "$scratch/floor-nan" $((NOW - 30)) 0 0 seven 3
expect_lines "free gauge not a number" "$(gauges_of "$LIB" "$scratch/floor-nan")" \
  "PASS	Hydra gauges - 30s old (budget 900s)" \
  "PASS	Hydra jobsets - none in error" \
  "FAIL	Hydra builder - the gauges read free space seven and floor 3, not two numbers"

# ── The evaluator journal count ───────────────────────────────────────
journal_clean="Dec 18 13:32:06 evo-x2 systemd[1]: Stopping Hydra Evaluator...
Dec 18 13:32:07 evo-x2 systemd[1]: hydra-evaluator.service: Deactivated successfully.
Dec 18 13:32:07 evo-x2 systemd[1]: Stopped Hydra Evaluator.
Dec 18 13:32:07 evo-x2 systemd[1]: Starting Hydra Evaluator...
Dec 18 13:32:07 evo-x2 systemd[1]: Started Hydra Evaluator.
Dec 18 13:35:02 evo-x2 systemd[1]: Starting Notify failure of hydra-evaluator.service...
-- No entries --"
[ "$(count_with "$LIB" "$journal_clean")" = 0 ] || fail "a clean stop of the evaluator counted as a failure"
[ "$(count_with "$LIB" "")" = 0 ] || fail "an empty journal counted as failures"

journal_failed="Dec 18 13:32:07 evo-x2 systemd[1]: hydra-evaluator.service: Main process exited, code=exited, status=1/FAILURE
Dec 18 13:32:07 evo-x2 systemd[1]: hydra-evaluator.service: Failed with result: 'exit-code'.
Dec 18 13:32:07 evo-x2 systemd[1]: hydra-evaluator.service: Triggering OnFailure=notify-failure@hydra-evaluator.service.
Dec 18 13:32:07 evo-x2 systemd[1]: Stopped Hydra Evaluator."
[ "$(count_with "$LIB" "$journal_failed")" = 2 ] || fail "a failed evaluator counted as something other than two lines"
(
  load_lib "$LIB"
  first="$(hydra_evaluator_failure_first "$journal_failed")"
  [[ "$first" == *"Failed with result"* ]] || fail "first failure line does not name the result: $first"
)
journal_onfailure_only="Dec 18 13:32:07 evo-x2 systemd[1]: hydra-evaluator.service: Triggering OnFailure=notify-failure@hydra-evaluator.service.
Dec 18 13:32:07 evo-x2 systemd[1]: Stopped Hydra Evaluator."
[ "$(count_with "$LIB" "$journal_onfailure_only")" = 1 ] || fail "the OnFailure line alone was not counted"

# ── The dump verdict table ────────────────────────────────────────────
# The mtimes are set with touch -d, so the table is read from the file
# system exactly as the section reads it.
expect_lines "dump not enabled" "$(dump_of "$LIB" "$scratch/none" no)" \
  "SKIP	Hydra database dump - not enabled (services.hydra-ci.backup.enable)"
expect_lines "dump directory missing" "$(dump_of "$LIB" "$scratch/none" yes)" \
  "WARN	Hydra database dump - $scratch/none does not exist: no dump was ever written"
mkdir -p "$scratch/empty-dir"
expect_lines "no dump yet" "$(dump_of "$LIB" "$scratch/empty-dir" yes)" \
  "WARN	Hydra database dump - no dump in $scratch/empty-dir yet"

mkdir -p "$scratch/dumps"
printf 'PGDMP' >"$scratch/dumps/hydra-2026-12-18.dump"
head -c 205385 /dev/zero >>"$scratch/dumps/hydra-2026-12-18.dump"
# The mtime is set after the last write: a later write would move it.
touch -d "@$((NOW - 3600))" "$scratch/dumps/hydra-2026-12-18.dump"
expect_lines "good dump" "$(dump_of "$LIB" "$scratch/dumps" yes)" \
  "PASS	Hydra database dump - hydra-2026-12-18.dump, 205390 bytes, 3600s old"

mkdir -p "$scratch/first-night"
printf 'x' >"$scratch/first-night/hydra-2026-12-16.dump"
touch -d "@$((NOW - 200000))" "$scratch/first-night/hydra-2026-12-16.dump"
: >"$scratch/first-night/hydra-2026-12-17.dump"
touch -d "@$((NOW - 40000))" "$scratch/first-night/hydra-2026-12-17.dump"
expect_lines "empty newest dump" "$(dump_of "$LIB" "$scratch/first-night" yes)" \
  "FAIL	Hydra database dump - hydra-2026-12-17.dump is empty (0 bytes)"

mkdir -p "$scratch/stale-dump"
printf 'x' >"$scratch/stale-dump/hydra-2026-12-15.dump"
touch -d "@$((NOW - 200000))" "$scratch/stale-dump/hydra-2026-12-15.dump"
expect_lines "stale dump" "$(dump_of "$LIB" "$scratch/stale-dump" yes)" \
  "WARN	Hydra database dump - hydra-2026-12-15.dump is 200000s old, past the 129600s budget"

# ── The section, through the report_* helpers ─────────────────────────
write_gauges "$scratch/gauges-healthy" $((NOW - 30)) 0
write_gauges "$scratch/gauges-stale" $((NOW - 5000)) 1
printf '%s\n' "$journal_clean" >"$scratch/journal-clean"
printf '%s\n' "$journal_failed" >"$scratch/journal-failed"

export HY_NOW="$NOW"
run_section() { # run_section — with the HY_* overrides of the moment
  VERDICTS=()
  (
    # Nothing in this file may depend on the state of the host it runs on:
    # a leg without an override reads nothing here.
    systemctl() { return 0; }
    load_lib "$LIB"
    hydra_section "$@"
    printf '%s\n' "${VERDICTS[@]}"
  )
}

healthy() { # healthy [web port] [queue runner port]; both when called with none
  local -a ports=("$@")
  [ "${#ports[@]}" -gt 0 ] || ports=(8121 8122)
  # Each value yields to one set by the caller (`HY_WEB_STATUS=503 healthy`).
  HY_UNIT_ENABLED=yes HY_SERVER_STATE="${HY_SERVER_STATE:-active}" HY_WEB_STATUS="${HY_WEB_STATUS:-200}" \
    HY_QUEUE_RUNNER_STATUS="${HY_QUEUE_RUNNER_STATUS:-404}" \
    HY_EVALUATOR_JOURNAL_FILE="$scratch/journal-clean" HY_EVALUATOR_JOURNAL_SINCE="2026-12-18 13:32:00" \
    HY_EVALUATOR_PATHS="${HY_EVALUATOR_PATHS-/var/lib/hydra/secrets /run/secrets}" \
    HY_METRICS_FILE="$scratch/gauges-healthy" HY_BACKUP_DIR="$scratch/dumps" HY_BACKUP_ENABLED="${HY_BACKUP_ENABLED:-yes}" \
    run_section "${ports[@]}"
}

# 8. not deployed: one SKIP, and nothing of the host is read.
expect_lines "not deployed" "$(HY_UNIT_ENABLED=no run_section 8121 8122)" \
  "SKIP Hydra - not deployed (enable services.hydra-ci)"

# 9. deployed and healthy: every leg has a verdict of its own.
expect_lines "healthy section" "$(healthy)" \
  "PASS Hydra server - active" \
  "PASS Hydra web interface - answers 200" \
  "PASS Hydra queue runner - its REST listener answers (404)" \
  "PASS Hydra evaluator - no failure booked since the switch at 2026-12-18 13:32:00" \
  "PASS Hydra evaluator - its mount namespace hides /var/lib/hydra/secrets" \
  "PASS Hydra gauges - 30s old (budget 900s)" \
  "PASS Hydra jobsets - none in error" \
  "PASS Hydra database dump - hydra-2026-12-18.dump, 205390 bytes, 3600s old"

# 10. the first night, and the stop that alerted once: a silent queue
#     runner, a failed evaluation, an evaluator booked as failed.
expect_lines "dead chain section" "$(
  HY_UNIT_ENABLED=yes HY_SERVER_STATE=active HY_WEB_STATUS=200 HY_QUEUE_RUNNER_STATUS=000 \
    HY_EVALUATOR_JOURNAL_FILE="$scratch/journal-failed" HY_EVALUATOR_JOURNAL_SINCE="2026-12-17 13:32:00" \
    HY_EVALUATOR_PATHS="/var/lib/hydra/secrets" \
    HY_METRICS_FILE="$scratch/gauges-stale" HY_BACKUP_DIR="$scratch/none" HY_BACKUP_ENABLED=yes \
    run_section 8121 8122
)" \
  "PASS Hydra server - active" \
  "PASS Hydra web interface - answers 200" \
  "FAIL Hydra queue runner - its REST listener does not answer" \
  "FAIL Hydra evaluator - 2 failure line(s) since the switch at 2026-12-17 13:32:00; first: Dec 18 13:32:07 evo-x2 systemd[1]: hydra-evaluator.service: Failed with result" \
  "PASS Hydra evaluator - its mount namespace hides /var/lib/hydra/secrets" \
  "FAIL Hydra gauges - 5000s old, past the 900s budget" \
  "WARN Hydra database dump - $scratch/none does not exist"

# 11. a web interface that answers an error, a server that is down, a
#     namespace that hides nothing.
out="$(HY_WEB_STATUS=503 healthy)"
[[ "$out" == *"FAIL Hydra web interface - answers 503 (the server is up but its listener serves nothing"* ]] || fail "an error answer of the web interface did not fail its leg: $out"
[[ "$out" == *"PASS Hydra queue runner - its REST listener answers"* ]] || fail "the web failure hid the queue runner's verdict: $out"
out="$(HY_SERVER_STATE=failed healthy)"
[[ "$out" == "FAIL Hydra server - failed (nothing is shown, evaluated or built"* ]] || fail "a down server did not fail its leg: $out"
out="$(HY_EVALUATOR_PATHS="/run/secrets" healthy)"
[[ "$out" == *"FAIL Hydra evaluator - its mount namespace does not hide /var/lib/hydra/secrets (InaccessiblePaths reads: /run/secrets)"* ]] || fail "a namespace without the secrets directory did not fail its leg: $out"

# 12. without a port from the manifest the two listener legs SKIP; the
#     rest of the section still reads.
expect_lines "no ports" "$(healthy "" "")" \
  "PASS Hydra server - active" \
  "SKIP Hydra web interface - port name 'hydra' not in this generation's manifest (probe skipped)" \
  "SKIP Hydra queue runner - port name 'hydra-queue-runner' not in this generation's manifest (probe skipped)" \
  "PASS Hydra evaluator - no failure booked" \
  "PASS Hydra evaluator - its mount namespace hides" \
  "PASS Hydra gauges" \
  "PASS Hydra jobsets" \
  "PASS Hydra database dump"

# 13. backups off: the last leg is a SKIP and the rest stands.
out="$(HY_BACKUP_ENABLED=no healthy)"
[[ "$out" == *"PASS Hydra gauges - 30s old"* && "$out" == *"SKIP Hydra database dump - not enabled (services.hydra-ci.backup.enable)"* ]] || fail "backups off did not turn the last leg into a SKIP and keep the rest: $out"

# 14. every FAIL of the section carries a stable name and a pointer.
out="$(HY_UNIT_ENABLED=yes HY_SERVER_STATE=inactive HY_WEB_STATUS=000 HY_QUEUE_RUNNER_STATUS=000 \
  HY_EVALUATOR_JOURNAL_FILE="$scratch/journal-failed" HY_EVALUATOR_PATHS="" \
  HY_METRICS_FILE="$scratch/not-there" HY_BACKUP_DIR="$scratch/first-night" HY_BACKUP_ENABLED=yes run_section 8121 8122)"
[[ "$out" == *"FAIL Hydra server - inactive (nothing is shown, evaluated or built"* ]] || fail "the server FAIL lacks its stable name and diagnosis: $out"
[[ "$out" == *"FAIL Hydra web interface - answers 000"* ]] || fail "the web FAIL does not name the status: $out"
[[ "$out" == *"FAIL Hydra gauges - no file at"* ]] || fail "the gauges FAIL lacks the path: $out"
[[ "$out" == *"FAIL Hydra database dump - hydra-2026-12-17.dump is empty (0 bytes)"* ]] || fail "the dump FAIL does not name the empty file: $out"
[[ "$out" == *"FAIL Hydra evaluator - its mount namespace does not hide"*"InaccessiblePaths reads: nothing"* ]] || fail "the namespace FAIL does not show what was read: $out"
case "$out" in
*"runbook docs/services/hydra.md"*) ;;
*) fail "a FAIL names no runbook" ;;
esac

# ── Wiring pins ───────────────────────────────────────────────────────
# The battery must run what was tested: the lib is sourced, the section is
# called between §29 and the summary with its two ports, it runs alone,
# and the manifest loader resolves those two names.
# shellcheck disable=SC2016  # the pattern is the battery's own line, quotes and all
grep -q 'source "$(dirname "${BASH_SOURCE\[0\]}")/lib/hydra-probe.sh"' "$SCRIPT" || fail "post-deploy-check.sh does not source lib/hydra-probe.sh"
s30_line="$(grep -n '^echo "=== §30 Hydra CI ==="$' "$SCRIPT" | cut -d: -f1)"
call_line="$(grep -n '^hydra_section "\$PORT_HYDRA" "\$PORT_HYDRA_QUEUE_RUNNER"$' "$SCRIPT" | cut -d: -f1 | tail -1)"
summary_line="$(grep -n '^# --- Summary ---$' "$SCRIPT" | cut -d: -f1)"
s29_line="$(grep -n '^echo "=== §29 Display telemetry ==="$' "$SCRIPT" | cut -d: -f1)"
[ -n "$s30_line" ] && [ -n "$call_line" ] && [ -n "$summary_line" ] && [ -n "$s29_line" ] || fail "§30 heading, its call, §29 or the summary heading was not found in post-deploy-check.sh"
[ "$s29_line" -lt "$s30_line" ] && [ "$s30_line" -lt "$call_line" ] && [ "$call_line" -lt "$summary_line" ] || fail "§30 is out of order: §29 at $s29_line, heading $s30_line, call $call_line, summary $summary_line"
grep -q '^--section-30-only)$' "$SCRIPT" || fail "post-deploy-check.sh has no --section-30-only runner"
# The section-only runner sits above the manifest loader's source block,
# so its own block must load the manifest.
s30_only_line="$(grep -n '^--section-30-only)$' "$SCRIPT" | cut -d: -f1)"
any_only_line="$(grep -n '^--section-\*-only)$' "$SCRIPT" | cut -d: -f1)"
[ -n "$s30_only_line" ] && [ -n "$any_only_line" ] || fail "the section-only runners were not found"
[ "$s30_only_line" -lt "$s30_line" ] || fail "the --section-30-only runner is not above the section"
# shellcheck disable=SC2016  # the pattern is the battery's own line, quotes and all
sed -n "${s30_only_line},${any_only_line}p" "$SCRIPT" | grep -q 'source "$(dirname "${BASH_SOURCE\[0\]}")/lib/integration-manifest-loader.sh"' || fail "the --section-30-only runner does not source the manifest loader its ports come from"
# shellcheck disable=SC2016  # the pattern is the battery's own line, quotes and all
sed -n "${s30_only_line},${any_only_line}p" "$SCRIPT" | grep -q 'source "$(dirname "${BASH_SOURCE\[0\]}")/lib/hydra-probe.sh"' || fail "the --section-30-only runner does not source lib/hydra-probe.sh (its first live run died on hydra_section: command not found)"
grep -q '^PORT_HYDRA=""$' "$LOADER" && grep -q '^  PORT_HYDRA="$(m_port hydra)" || true$' "$LOADER" || fail "the manifest loader does not resolve port 'hydra'"
grep -q '^PORT_HYDRA_QUEUE_RUNNER=""$' "$LOADER" && grep -q '^  PORT_HYDRA_QUEUE_RUNNER="$(m_port hydra-queue-runner)" || true$' "$LOADER" || fail "the manifest loader does not resolve port 'hydra-queue-runner'"

# ── The section-only runner, end to end ─────────────────────────────────
# The pins above read lines; these two run the real entry point. Its first
# live run died on "hydra_section: command not found": the runner loaded
# the manifest and not the library, and no pin saw it. Nothing of the host
# is read: the manifest is a fixture and every surface is overridden.
printf '{"ports":{"hydra":8121,"hydra-queue-runner":8122},"services":{}}\n' >"$scratch/manifest.json"
# runner_out <env...> — runs the battery with --section-30-only into
# runner.out and sets RUNNER_RC (in the caller's shell: never inside a
# $(...), a variable set there does not come back); runner_text reads the
# run back with its colours stripped.
runner_out() {
  RUNNER_RC=0
  (cd "$here/.." && env SYSTEMNIX_MANIFEST="$scratch/manifest.json" "$@" bash scripts/post-deploy-check.sh --section-30-only) >"$scratch/runner.out" 2>&1 || RUNNER_RC=$?
}
runner_text() {
  sed 's/\x1b\[[0-9;]*m//g' "$scratch/runner.out"
}
runner_out HY_UNIT_ENABLED=no
out="$(runner_text)"
[ "$RUNNER_RC" = 0 ] || fail "the section-only runner on a host without Hydra exited $RUNNER_RC: $out"
case "$out" in
*'=== §30 Hydra CI (section-only run) ==='*'SKIP Hydra - not deployed (enable services.hydra-ci)'*) ;;
*) fail "the section-only runner did not print its heading and the not-deployed verdict: $out" ;;
esac
[ "$(printf '%s\n' "$out" | grep -c '^PASS Hydra \|^FAIL Hydra \|^SKIP Hydra \|^WARN Hydra ')" = 1 ] || fail "the section-only runner read something of a host without Hydra: $out"
case "$out" in *'PASS: 0  FAIL: 0  SKIP: 1  WARN: 0'*) ;; *) fail "the section-only runner's summary is not one SKIP on a host without Hydra: $out" ;; esac
runner_out HY_UNIT_ENABLED=yes HY_NOW="$NOW" HY_SERVER_STATE=inactive HY_WEB_STATUS=000 HY_QUEUE_RUNNER_STATUS=000 \
  HY_EVALUATOR_JOURNAL_FILE="$scratch/journal-failed" HY_EVALUATOR_JOURNAL_SINCE="2026-12-18 13:32:00" HY_EVALUATOR_PATHS="" \
  HY_METRICS_FILE="$scratch/not-there" HY_BACKUP_DIR="$scratch/first-night" HY_BACKUP_ENABLED=yes
out="$(runner_text)"
[ "$RUNNER_RC" = 1 ] || fail "the section-only runner on a dead host exited $RUNNER_RC (a FAIL must exit 1): $out"
case "$out" in *'command not found'* | *'unbound variable'*) fail "the section-only runner broke on the entry point: $out" ;; esac
[ "$(printf '%s\n' "$out" | grep -c '^FAIL Hydra ')" -ge 4 ] || fail "the section-only runner on a dead host reported fewer than four FAILs: $out"
case "$out" in *'FAIL: '*"  SKIP: "*) ;; *) fail "the section-only runner on a dead host printed no summary: $out" ;; esac

# ── Mutation legs ─────────────────────────────────────────────────────
# A lib whose age check can never fire must turn the stale verdict into
# a PASS: that is what proves the stale leg above is live.
sed 's/^  if \[ "\$age" -gt "\$HY_MAX_METRICS_AGE" \] || \[ "\$age" -lt -60 \]; then$/  if false; then  # mutated/' "$LIB" >"$scratch/lib-mutated.sh"
grep -q '^  if false; then  # mutated$' "$scratch/lib-mutated.sh" || fail "the age mutation did not take (the check's line changed shape)"
out="$(gauges_of "$scratch/lib-mutated.sh" "$scratch/stale")"
[[ "$out" == "PASS	Hydra gauges - 1000s old"* ]] || fail "the mutated lib still fails a stale file (the mutation leg proves nothing): $out"
# A count that reads only one of the two failure lines misses a unit
# whose only trace is the notification it triggered.
sed 's/OnFailure=|Failed with result/Failed with result/' "$LIB" >"$scratch/lib-mutated-count.sh"
[ "$(count_with "$scratch/lib-mutated-count.sh" "$journal_onfailure_only")" = 0 ] || fail "the count mutation did not take"
[ "$(count_with "$LIB" "$journal_onfailure_only")" = 1 ] || fail "the pristine lib does not count the OnFailure line"
# A builder verdict whose comparison can never say "below" turns a store
# under the floor into a PASS: that is what proves leg 8 is live.
sed 's/(a + 0 < b + 0)/(0 < 0)/' "$LIB" >"$scratch/lib-mutated-floor.sh"
grep -q '(0 < 0)' "$scratch/lib-mutated-floor.sh" || fail "the floor mutation did not take (the check's line changed shape)"
out="$(gauges_of "$scratch/lib-mutated-floor.sh" "$scratch/floor-under")"
[[ "$out" == *$'\n''PASS	Hydra builder - the store has 7.55% free (floor 10%)'* ]] || fail "the mutated lib still fails a store under the floor (the mutation leg proves nothing): $out"
[ "$(gauges_of "$LIB" "$scratch/floor-under" | grep -c '^FAIL	Hydra builder')" = 1 ] || fail "the pristine lib does not fail a store under the floor"
# Comment-only control: the pristine lib fails a stale file (already
# asserted in 3).

echo "post-deploy hydra selftest: all expectations held"
