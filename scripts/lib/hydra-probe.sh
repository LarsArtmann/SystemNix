# shellcheck shell=bash
# hydra-probe — post-deploy §30: what a deploy can break in Hydra
# (services.hydra-ci, runbook docs/services/hydra.md).
#
# Each leg reads a failure this host has had, or was one upstream edit
# away from: a queue runner that stops scheduling while the web interface
# stays up; an evaluator that a deploy stops and systemd then books as
# failed; an evaluation that fails on every attempt, so no build ever turns
# red; a collector that stops writing its gauges, which node_exporter then
# serves forever; a builder that schedules nothing while the store is
# under its floor and says so nowhere; a secrets directory the
# evaluator's namespace no longer hides; a database dump that stops or
# comes out empty.
#
# The verdict tables are pure (hydra_gauges_verdicts,
# hydra_evaluator_failure_count, hydra_dump_verdicts) and
# fixture-tested by scripts/test-post-deploy-hydra.sh (flake check
# post-deploy-hydra-selftest). Every surface the section reads is
# env-overridable, so the section-only runner and the fixtures never need
# a live Hydra.
#
# Sourced by post-deploy-check.sh; needs its report_* helpers and
# unit_enabled (lib/unit-enabled-probe.sh).

HY_METRICS_FILE="${HY_METRICS_FILE:-/var/lib/prometheus-node-exporter/textfile_collectors/hydra.prom}"
HY_NOW="${HY_NOW:-}" # fixture override: the epoch every age is taken from
# The collector runs every 5 minutes. Three missed runs in a row is a
# collector that stopped, not one that is late.
HY_MAX_METRICS_AGE="${HY_MAX_METRICS_AGE:-900}"
# The dump runs nightly (02:50, up to 10 minutes later). A day and a half
# without one is a stopped job.
HY_MAX_DUMP_AGE="${HY_MAX_DUMP_AGE:-129600}"
HY_BACKUP_DIR="${HY_BACKUP_DIR:-/mnt/pool/backups/hydra}"
HY_SECRETS_DIR="${HY_SECRETS_DIR:-/var/lib/hydra/secrets}"
# Fixture overrides (empty = read the host).
HY_UNIT_ENABLED="${HY_UNIT_ENABLED:-}"               # yes | no
HY_SERVER_STATE="${HY_SERVER_STATE:-}"               # active | inactive | failed | ...
HY_BACKUP_ENABLED="${HY_BACKUP_ENABLED:-}"           # yes | no
HY_WEB_STATUS="${HY_WEB_STATUS:-}"                   # an HTTP status code
HY_QUEUE_RUNNER_STATUS="${HY_QUEUE_RUNNER_STATUS:-}" # an HTTP status code
HY_EVALUATOR_JOURNAL_FILE="${HY_EVALUATOR_JOURNAL_FILE:-}" # a file in place of the journal
HY_EVALUATOR_JOURNAL_SINCE="${HY_EVALUATOR_JOURNAL_SINCE:-}" # the window that file stands for
HY_EVALUATOR_PATHS="${HY_EVALUATOR_PATHS:-}"         # the unit's InaccessiblePaths value

# hydra_gauge <gauges text> <name> → the gauge's value, or nothing.
hydra_gauge() {
  awk -v name="$2" '$1 == name { print $2; exit }' <<<"$1"
}

# hydra_errored_jobset_names <gauges text> - "name (message); …" for
# every hydra_jobset_error series the collector wrote (project:jobset and
# the evaluation's error), empty when it wrote none. The jobset FAIL of
# the battery used to carry the count alone (2026-12-20).
hydra_errored_jobset_names() {
  awk '
    /^hydra_jobset_error\{/ {
      line = $0
      name = line
      sub(/^.*name="/, "", name)
      sub(/".*$/, "", name)
      message = ""
      if (match(line, /message="/)) {
        message = substr(line, RSTART + RLENGTH)
        sub(/"\} 1$/, "", message)
        gsub(/\\"/, "\"", message)
      }
      printf "%s%s", sep, name
      if (message != "") printf " (%s)", message
      sep = "; "
    }
  ' <<<"$1"
}

# hydra_builder_floor_verdict <gauges text>
# One verdict line: the builder schedules no build while the store has
# less free space than its floor, and nothing in the journal says so
# (two days of waiting builds, 2026-12-17 to 2026-12-19). The two gauges
# are the two numbers the builder compares. A file without either, from
# a collector older than the gauges, says nothing about the builder.
hydra_builder_floor_verdict() {
  local free="" floor="" value=""
  free="$(hydra_gauge "$1" hydra_builder_store_free_percent)"
  floor="$(hydra_gauge "$1" hydra_builder_store_free_floor_percent)"
  if [ -z "$free" ] && [ -z "$floor" ]; then
    return 0
  fi
  for value in "$free" "$floor"; do
    case "$value" in
      '' | *[!0-9.]*)
        printf 'FAIL\tHydra builder - the gauges read free space %s and floor %s, not two numbers\n' "${free:-nothing}" "${floor:-nothing}"
        return 0
        ;;
    esac
  done
  if [ "$(awk -v a="$free" -v b="$floor" 'BEGIN { print (a + 0 < b + 0) ? "below" : "above" }')" = below ]; then
    printf 'FAIL\tHydra builder - the store has %s%% free, under the builder floor of %s%%: it schedules no build while the store is this full and logs nothing, so every build waits (reclaim space on the store or lower services.hydra-ci.builder.storeFreePercentFloor; the waiting builds are not lost)\n' "$free" "$floor"
  else
    printf 'PASS\tHydra builder - the store has %s%% free (floor %s%%)\n' "$free" "$floor"
  fi
}

# hydra_gauges_verdicts <gauges file> <now epoch>
# Prints VERDICT<TAB>text lines: first whether the file is a reading of
# this collector at all (its stamp), then what it says about the jobsets
# and the builds. A file without a fresh stamp says nothing about now: no
# verdict of its content follows that one. Never fails: an unreadable file
# is a verdict, not an error of the probe.
hydra_gauges_verdicts() {
  local text="" stamp="" age="" errored="" unfinished="" names="" which=""
  if [ ! -r "$1" ]; then
    printf 'FAIL\tHydra gauges - no file at %s: the collector never published, so nothing watches the jobsets (journalctl -u hydra-metrics.service; runbook docs/services/hydra.md)\n' "$1"
    return 0
  fi
  text="$(cat "$1" 2>/dev/null || true)"
  stamp="$(hydra_gauge "$text" hydra_metrics_published_unix)"
  case "$stamp" in
    '' | *[!0-9]*)
      printf 'FAIL\tHydra gauges - %s carries no hydra_metrics_published_unix: a file of a collector that stopped before its last line, or of a generation older than the stamp (journalctl -u hydra-metrics.service; runbook docs/services/hydra.md)\n' "$1"
      return 0
      ;;
  esac
  age=$(( $2 - stamp ))
  if [ "$age" -gt "$HY_MAX_METRICS_AGE" ] || [ "$age" -lt -60 ]; then
    printf 'FAIL\tHydra gauges - %ss old, past the %ss budget: the collector stopped publishing and every Hydra gauge is a frozen reading (journalctl -u hydra-metrics.service; runbook docs/services/hydra.md)\n' "$age" "$HY_MAX_METRICS_AGE"
    return 0
  fi
  printf 'PASS\tHydra gauges - %ss old (budget %ss)\n' "$age" "$HY_MAX_METRICS_AGE"
  errored="$(hydra_gauge "$text" hydra_jobsets_with_error)"
  case "$errored" in
    '' | *[!0-9]*)
      printf 'FAIL\tHydra gauges - hydra_jobsets_with_error reads %s, not a number\n' "${errored:-nothing}"
      return 0
      ;;
  esac
  if [ "$errored" -gt 0 ]; then
    names="$(hydra_errored_jobset_names "$text")"
    if [ -n "$names" ]; then
      which=": $names"
    else
      which=" (the collector named none: the file carries no hydra_jobset_error series)"
    fi
    printf 'FAIL\tHydra jobsets - %s whose last evaluation failed%s: a repository that cannot be fetched, or a flake that does not evaluate; their builds and commit statuses stop and no build turns red (journalctl -u hydra-evaluator -n 80; runbook docs/services/hydra.md)\n' "$errored" "$which"
  else
    printf 'PASS\tHydra jobsets - none in error\n'
  fi
  hydra_builder_floor_verdict "$text"
  unfinished="$(hydra_gauge "$text" hydra_builds_unfinished)"
  case "$unfinished" in
    '' | *[!0-9]*) unfinished=0 ;;
  esac
  if [ "$unfinished" -gt 0 ]; then
    printf 'SKIP\tHydra builds - %s unfinished (scheduled or running; the queue page in the web interface lists them)\n' "$unfinished"
  fi
}

# hydra_evaluator_failure_count <journal text>
# The lines that book the evaluator as failed. A deploy stops the
# evaluator (a build may replace it) and starts it again; with
# `SuccessExitStatus = 1` that stop is a clean exit, and these two shapes
# are what systemd prints when it is not. The text is read in full
# (a here-string, never a pipe into grep -q).
hydra_evaluator_failure_count() {
  grep -c -E 'OnFailure=|Failed with result' <<<"$1" || true
}

# hydra_evaluator_failure_first <journal text>
hydra_evaluator_failure_first() {
  grep -m 1 -E 'OnFailure=|Failed with result' <<<"$1" | cut -c1-220
}

# hydra_switch_time — when the running generation was activated (the mtime
# of /run/current-system), in the form journalctl --since takes. The mtime
# is set by the activation, at a switch and at a boot alike.
hydra_switch_time() {
  local epoch=""
  epoch="$(stat -c %Y /run/current-system 2>/dev/null || true)"
  case "$epoch" in
    '' | *[!0-9]*) date -d '-1 hour' '+%F %T' ;;
    *) date -d "@$epoch" '+%F %T' ;;
  esac
}

# hydra_dump_verdicts <backup dir> <now epoch> <enabled: yes | no>
# The newest dump of the directory: absent is a WARN (nothing is lost
# while the database itself is intact), an EMPTY file is a FAIL (a dump
# that failed and left its file behind reads as a backup), and a stale one
# is a WARN.
hydra_dump_verdicts() {
  local dir="$1" now="$2" newest="" mtime="" size="" name="" age=""
  if [ "$3" = no ]; then
    printf 'SKIP\tHydra database dump - not enabled (services.hydra-ci.backup.enable)\n'
    return 0
  fi
  if [ ! -d "$dir" ]; then
    printf 'WARN\tHydra database dump - %s does not exist: no dump was ever written (the job starts 10 minutes after a boot and runs nightly; journalctl -u hydra-backup.service)\n' "$dir"
    return 0
  fi
  newest="$(find "$dir" -maxdepth 1 -name 'hydra-*.dump' -printf '%T@ %s %f\n' 2>/dev/null | sort -rn | head -1)"
  if [ -z "$newest" ]; then
    printf 'WARN\tHydra database dump - no dump in %s yet (the job starts 10 minutes after a boot and runs nightly; journalctl -u hydra-backup.service)\n' "$dir"
    return 0
  fi
  mtime="${newest%% *}"
  mtime="${mtime%.*}"
  size="${newest#* }"
  size="${size%% *}"
  name="${newest##* }"
  case "$mtime" in
    '' | *[!0-9]*) mtime=0 ;;
  esac
  if [ "${size:-0}" -eq 0 ]; then
    printf 'FAIL\tHydra database dump - %s is empty (0 bytes): the dump failed and left its file behind, so a backup that restores nothing stands in the directory (journalctl -u hydra-backup.service; runbook docs/services/hydra.md)\n' "$name"
    return 0
  fi
  age=$(( now - mtime ))
  if [ "$age" -gt "$HY_MAX_DUMP_AGE" ]; then
    printf 'WARN\tHydra database dump - %s is %ss old, past the %ss budget: the nightly job stopped or fails (journalctl -u hydra-backup.service; runbook docs/services/hydra.md)\n' "$name" "$age" "$HY_MAX_DUMP_AGE"
  else
    printf 'PASS\tHydra database dump - %s, %s bytes, %ss old\n' "$name" "$size" "$age"
  fi
}

# hydra_section — §30, called from the battery and by --section-30-only.
# $1 is the web port and $2 the queue runner's REST port, both from the
# integration manifest (empty: that leg SKIPs, the manifest loader has
# already said why).
hydra_section() {
  local enabled="$HY_UNIT_ENABLED" state="$HY_SERVER_STATE" status=""
  local web_port="${1:-}" queue_port="${2:-}"
  local text="" since="" count=0 first="" paths="" verdicts="" verdict="" line=""
  if [ -z "$enabled" ]; then
    if unit_enabled hydra-server.service; then enabled=yes; else enabled=no; fi
  fi
  if [ "$enabled" != yes ]; then
    report_skip "Hydra - not deployed (enable services.hydra-ci)"
    return 0
  fi
  if [ -z "$state" ]; then
    state="$(systemctl is-active hydra-server.service 2>/dev/null || true)"
  fi
  if [ "$state" = active ]; then
    report_pass "Hydra server - active"
  else
    report_fail "Hydra server - ${state:-unknown} (nothing is shown, evaluated or built; journalctl -u hydra-server -n 50; runbook docs/services/hydra.md)"
  fi

  if [ -z "$web_port" ]; then
    report_skip "Hydra web interface - port name 'hydra' not in this generation's manifest (probe skipped)"
  else
    status="$HY_WEB_STATUS"
    if [ -z "$status" ]; then
      status="$(curl -s --max-time 10 -o /dev/null -w '%{http_code}' "http://localhost:${web_port}/" 2>/dev/null || true)"
    fi
    if [ "$status" = 200 ]; then
      report_pass "Hydra web interface - answers 200"
    else
      report_fail "Hydra web interface - answers ${status:-000} (the server is up but its listener serves nothing; journalctl -u hydra-server -n 50; runbook docs/services/hydra.md)"
    fi
  fi

  # Any HTTP answer counts, as in the collector: the question is whether
  # the listener exists. A web interface that stays up beside a dead queue
  # runner was the shape that hid a stopped build chain.
  if [ -z "$queue_port" ]; then
    report_skip "Hydra queue runner - port name 'hydra-queue-runner' not in this generation's manifest (probe skipped)"
  else
    status="$HY_QUEUE_RUNNER_STATUS"
    if [ -z "$status" ]; then
      status="$(curl -s --max-time 5 -o /dev/null -w '%{http_code}' "http://localhost:${queue_port}/" 2>/dev/null || true)"
    fi
    if [ -z "$status" ] || [ "$status" = 000 ]; then
      report_fail "Hydra queue runner - its REST listener does not answer: nothing is scheduled or built while the web interface stays up (journalctl -u hydra-queue-runner -n 50; runbook docs/services/hydra.md)"
    else
      report_pass "Hydra queue runner - its REST listener answers (${status})"
    fi
  fi

  if [ -n "$HY_EVALUATOR_JOURNAL_FILE" ]; then
    text="$(cat "$HY_EVALUATOR_JOURNAL_FILE" 2>/dev/null || true)"
    since="${HY_EVALUATOR_JOURNAL_SINCE:-the fixture journal}"
  else
    since="$(hydra_switch_time)"
    text="$(journalctl -u hydra-evaluator.service --no-pager -q --since "$since" 2>/dev/null || true)"
  fi
  count="$(hydra_evaluator_failure_count "$text")"
  if [ "$count" -eq 0 ]; then
    report_pass "Hydra evaluator - no failure booked since the switch at ${since}"
  else
    first="$(hydra_evaluator_failure_first "$text")"
    report_fail "Hydra evaluator - ${count} failure line(s) since the switch at ${since}; first: ${first:-unreadable} (a deploy stops the evaluator and starts it again, and that stop must not be a failure; a crash must be seen; journalctl -u hydra-evaluator -n 80; runbook docs/services/hydra.md)"
  fi

  paths="$HY_EVALUATOR_PATHS"
  if [ -z "$paths" ]; then
    paths="$(systemctl show hydra-evaluator.service -p InaccessiblePaths --value 2>/dev/null || true)"
  fi
  if [[ " ${paths} " == *" ${HY_SECRETS_DIR} "* ]]; then
    report_pass "Hydra evaluator - its mount namespace hides ${HY_SECRETS_DIR}"
  else
    report_fail "Hydra evaluator - its mount namespace does not hide ${HY_SECRETS_DIR} (InaccessiblePaths reads: ${paths:-nothing}): every flake Hydra evaluates could read the Forgejo tokens (runbook docs/services/hydra.md)"
  fi

  # Captured first: the verdict loop must not run in a pipeline subshell,
  # where the counters it bumps would be lost.
  verdicts="$(hydra_gauges_verdicts "$HY_METRICS_FILE" "${HY_NOW:-$(date +%s)}")"
  while IFS=$'\t' read -r verdict line; do
    [ -n "$verdict" ] || continue
    case "$verdict" in
      PASS) report_pass "$line" ;;
      FAIL) report_fail "$line" ;;
      *) report_skip "$line" ;;
    esac
  done <<<"$verdicts"

  local backup="$HY_BACKUP_ENABLED"
  if [ -z "$backup" ]; then
    if unit_enabled hydra-backup.timer; then backup=yes; else backup=no; fi
  fi
  verdicts="$(hydra_dump_verdicts "$HY_BACKUP_DIR" "${HY_NOW:-$(date +%s)}" "$backup")"
  while IFS=$'\t' read -r verdict line; do
    [ -n "$verdict" ] || continue
    case "$verdict" in
      PASS) report_pass "$line" ;;
      FAIL) report_fail "$line" ;;
      WARN) report_warn "$line" ;;
      *) report_skip "$line" ;;
    esac
  done <<<"$verdicts"
}
