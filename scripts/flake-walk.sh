#!/usr/bin/env bash
# flake-walk.sh: the whole-flake evaluation walk, off the deploy path
# (2026-12-15). Runbook: docs/services/flake-walk.md.
#
# `nix flake check --no-build` on this flake costs 17-24 GiB and 8-28 min
# (docs/agents/nix-flakes.md, "flake-check memory profile"). The pre-deploy
# battery paid that on every attempt until 2026-12-11; it now gates the
# deploy target alone, and this walk owns the other question: is the whole
# flake healthy.
#
# One run decides in this order, and each decision is final for the run:
#   not due   This tree already has a verdict, the last walk finished within
#             FLAKE_WALK_MIN_INTERVAL_SEC, the last attempt without a verdict
#             lies within FLAKE_WALK_RETRY_SEC, or this tree has used up its
#             FLAKE_WALK_MAX_INCONCLUSIVE attempts. Exit 0.
#   not calm  MemAvailable is under FLAKE_WALK_MEM_FLOOR_KIB, a deploy is in
#             flight, or the nix admission gate refuses
#             (scripts/nix-admission-gate.sh owns the calm band). Exit 0; the
#             next timer tick tries again. The walk has no way past that
#             band: the gate's ADMISSION_GATE_FORCE is ignored here.
#   walk      Then the verdict.
#
# Verdicts:
#   pass          nix exited 0. Exit 0.
#   partial       nix could not evaluate some blocks only because a store
#                 path is absent or a substituter was unreachable (the
#                 known-benign classes of the pre-deploy vocabulary). Exit 0.
#   fail          at least one real error block. Exit 1.
#   inconclusive  only fetch or lock errors, or nix died before it printed a
#                 verdict (time budget, signal). Nothing was learned. Exit 1.
#   yielded       a deploy started mid-walk, or the unit was stopped: the
#                 walk stopped nix and says nothing about the flake. Exit 0.
# pass, partial and fail are stamped as the verdict of the tree; every other
# outcome leaves the tree due. Exit 1 fires the failure toast (the unit's
# OnFailure), exit 2 is an internal error.
#
# A walk in flight stops within FLAKE_WALK_POLL_SEC of a deploy starting:
# a deploy is the one thing this 20 GiB job must never compete with.
#
# Every exit publishes the flake_walk_* gauges to FLAKE_WALK_PROM_FILE (an
# empty value turns metrics off).
#
# Seams, all environment, for scripts/test-flake-walk.sh: FLAKE_WALK_REPO,
# FLAKE_WALK_STATE_DIR, FLAKE_WALK_PROM_FILE, FLAKE_WALK_GATE,
# FLAKE_WALK_NIX, FLAKE_WALK_MEMINFO, FLAKE_WALK_DEPLOY_LOGS, the
# FLAKE_WALK_* limits below, and the gate's PSI_IO_SRC and PSI_MEM_SRC.
set -o errexit
set -o nounset
set -o pipefail

repo="${FLAKE_WALK_REPO:-$PWD}"
state_dir="${FLAKE_WALK_STATE_DIR:-/var/lib/flake-walk}"
prom_file="${FLAKE_WALK_PROM_FILE-/var/lib/prometheus-node-exporter/textfile_collectors/flake-walk.prom}"
gate="${FLAKE_WALK_GATE:-}"
nix_bin="${FLAKE_WALK_NIX:-nix}"
meminfo="${FLAKE_WALK_MEMINFO:-/proc/meminfo}"
deploy_logs="${FLAKE_WALK_DEPLOY_LOGS:-/var/log/systemnix-deploys}"
psi_io="${PSI_IO_SRC:-/proc/pressure/io}"
psi_mem="${PSI_MEM_SRC:-/proc/pressure/memory}"

mem_floor_kib="${FLAKE_WALK_MEM_FLOOR_KIB:-$((30 * 1048576))}"
min_interval="${FLAKE_WALK_MIN_INTERVAL_SEC:-21600}"
retry_after="${FLAKE_WALK_RETRY_SEC:-3600}"
max_inconclusive="${FLAKE_WALK_MAX_INCONCLUSIVE:-3}"
max_seconds="${FLAKE_WALK_MAX_SEC:-3600}"
poll_seconds="${FLAKE_WALK_POLL_SEC:-30}"
kill_grace="${FLAKE_WALK_KILL_GRACE_SEC:-15}"
keep_log_days="${FLAKE_WALK_KEEP_LOG_DAYS:-30}"
max_messages=5

# The repo is read-only to this unit; without this git would still try to
# refresh the index on diff.
export GIT_OPTIONAL_LOCKS=0

since_ts=0
finish_ts=0
finish_verdict=""
finish_key=""
attempt_ts=0
attempt_key=""
attempt_outcome=""
attempt_count=0
due_ts=0
run_ts=0
run_outcome="error"
errors_real=0
errors_benign=0
errors_fetch=0
error_messages=""
error_fetch_text=""
walk_pid=0
walk_rc=0
walk_duration=0
yielded=0
interrupted=0
newest_deploy_log=""
force_arg=0

log() {
  printf 'flake-walk: %s\n' "$*"
}

die() {
  run_outcome="error"
  log "ERROR: $*"
  finish 2
}

skip() {
  run_outcome="skip"
  log "SKIP: $*"
  finish 0
}

whole_number() {
  case "$2" in
    '' | *[!0-9]*) die "FLAKE_WALK_$1 must be a whole number, got '$2'" ;;
  esac
}

number_or_zero() {
  case "$1" in
    '' | *[!0-9]*) printf '0' ;;
    *) printf '%s' "$1" ;;
  esac
}

minutes() {
  printf '%d' "$((($1 + 59) / 60))"
}

stamp_time() {
  date -d "@$1" '+%F %T' 2>/dev/null || printf '%s' "$1"
}

# Rename-only writes: a stamp is never seen half written.
write_stamp() {
  printf '%s\n' "$2" >"$1.tmp"
  mv -f "$1.tmp" "$1"
}

# A stamp line is "<unix time> <words...>". A damaged stamp reads as absent:
# the worst case is one walk too many, never a walk that never comes.
read_state() {
  local line first second third fourth
  line=$(head -n 1 "$state_dir/since" 2>/dev/null) || line=""
  read -r first _ <<<"$line" || true
  since_ts=$(number_or_zero "${first:-}")
  line=$(head -n 1 "$state_dir/last-finish" 2>/dev/null) || line=""
  read -r first second third _ <<<"$line" || true
  finish_ts=$(number_or_zero "${first:-}")
  finish_verdict="${second:-}"
  finish_key="${third:-}"
  line=$(head -n 1 "$state_dir/last-attempt" 2>/dev/null) || line=""
  read -r first second third fourth _ <<<"$line" || true
  attempt_ts=$(number_or_zero "${first:-}")
  attempt_key="${second:-}"
  attempt_outcome="${third:-}"
  attempt_count=$(number_or_zero "${fourth:-}")
}

# What nix will evaluate: HEAD, the uncommitted tracked changes, and the
# names of untracked files (a new module on disk changes every eval before
# anything commits it).
tree_key() {
  local head
  head=$(git -C "$repo" rev-parse HEAD 2>/dev/null) || return 1
  {
    printf '%s\n' "$head"
    git -C "$repo" diff --binary HEAD || return 1
    git -C "$repo" ls-files --others --exclude-standard -z || return 1
  } | sha256sum | cut -c1-16
}

mem_available_kib() {
  awk '$1 == "MemAvailable:" { print $2; exit }' "$meminfo"
}

# deploy.sh opens /var/log/systemnix-deploys/<start time>.log before it
# takes its lock and appends "deploy exited code=N" on every exit path. Its
# lock file lives in /tmp, which PrivateTmp hides from this unit, so the
# newest log without that line is the in-flight deploy. One whose last write
# is older than FLAKE_WALK_DEPLOY_STALE_SEC died without the line (SIGKILL,
# power) and is not held against the walk forever.
deploy_stale="${FLAKE_WALK_DEPLOY_STALE_SEC:-$((3 * 3600))}"

deploy_in_flight() {
  local f age
  newest_deploy_log=""
  for f in "$deploy_logs"/*.log; do
    [ -e "$f" ] || continue
    newest_deploy_log=$f
  done
  [ -n "$newest_deploy_log" ] || return 1
  if grep -q 'deploy exited code=' "$newest_deploy_log"; then
    return 1
  fi
  age=$(stat -c %Y "$newest_deploy_log" 2>/dev/null) || return 0
  [ $(($(date +%s) - age)) -lt "$deploy_stale" ]
}

# /proc/<pid>/stat holds the state letter after the last ")" (a comm may
# contain spaces). A zombie counts as gone.
process_running() {
  local state
  state=$(awk '{ print substr($0, index($0, ")") + 2, 1) }' "/proc/$1/stat" 2>/dev/null) || true
  [ -n "$state" ] && [ "$state" != "Z" ]
}

# TERM to `timeout`, which forwards it to nix and kills nix after
# FLAKE_WALK_KILL_GRACE_SEC; this loop waits longer than that before it
# kills `timeout` itself, so nix can never outlive it.
stop_walk() {
  local waited=0
  [ "$walk_pid" -gt 0 ] || return 0
  kill -TERM "$walk_pid" 2>/dev/null || true
  while process_running "$walk_pid" && [ "$waited" -lt $((kill_grace + 5)) ]; do
    sleep 1
    waited=$((waited + 1))
  done
  if process_running "$walk_pid"; then
    kill -KILL "$walk_pid" 2>/dev/null || true
  fi
}

# Invoked by the trap main sets around the walk.
# shellcheck disable=SC2329
on_signal() {
  interrupted=1
  stop_walk
}

matches() {
  grep -Eq -- "$2" <<<"$1"
}

# The message of an error block is its last "error: " line: nix >= 2.26
# prints a bare `error:` headline above the trace and the text below.
error_message() {
  local line message=""
  while IFS= read -r line; do
    if [[ "$line" =~ ^[[:space:]]*error:\  ]]; then
      message=$line
    fi
  done <<<"$1"
  printf '%s' "${message:-<no message line>}"
}

# One error block. The order is the pre-deploy vocabulary
# (scripts/lib/vendor-freshness.sh, the twin of the old check #1): benign
# first, because a narinfo that cannot be downloaded is also "unable to
# download". Fetch and lock errors say nothing about the flake.
classify_block() {
  local block=$1
  if matches "$block" 'is not valid|unable to download .*\.narinfo'; then
    errors_benign=$((errors_benign + 1))
  elif matches "$block" 'Permission denied \(publickey\)|Could not read from remote repository|Could not resolve|Failed to connect|Connection refused|Connection timed out|Operation timed out|SSL certificate problem|HTTP error [0-9]+|unable to download|[Ff]ailed to fetch|--no-write-lock-file|flake\.lock|lock file|locked [Ff]lake'; then
    errors_fetch=$((errors_fetch + 1))
    error_fetch_text+="$block"$'\n'
  else
    errors_real=$((errors_real + 1))
    error_messages+="$(error_message "$block")"$'\n'
  fi
}

# Nix output is a stream of lines where every top-level message starts at
# column 0 with its own keyword; an error block runs from an `error:` line
# to the next such message.
classify() {
  local line block=""
  errors_real=0
  errors_benign=0
  errors_fetch=0
  error_messages=""
  error_fetch_text=""
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      error:*)
        if [ -n "$block" ]; then
          classify_block "$block"
        fi
        block=$line
        ;;
      warning:* | trace:* | "checking "* | "derivation evaluated"* | "evaluating "* | "evaluation warning:"*)
        if [ -n "$block" ]; then
          classify_block "$block"
        fi
        block=""
        ;;
      *)
        if [ -n "$block" ]; then
          block+=$'\n'"$line"
        fi
        ;;
    esac
  done <"$1"
  if [ -n "$block" ]; then
    classify_block "$block"
  fi
}

gauge() {
  printf '%s %s\n' "$1" "$2"
}

# One time series per candidate value; only the current one is 1.
flag() {
  local -a candidates
  read -r -a candidates <<<"$3"
  local value
  for value in "${candidates[@]}"; do
    if [ "$value" = "$2" ]; then
      printf '%s{%s="%s"} 1\n' "$1" "$4" "$value"
    else
      printf '%s{%s="%s"} 0\n' "$1" "$4" "$value"
    fi
  done
}

publish_metrics() {
  local tmp
  [ -n "$prom_file" ] || return 0
  tmp=$(mktemp "$prom_file.tmp.XXXXXX") || return 1
  if ! {
    printf '# HELP flake_walk_since_unix Unix time of the first run of this unit (the freshness clock before any verdict).\n'
    printf '# TYPE flake_walk_since_unix gauge\n'
    gauge flake_walk_since_unix "$since_ts"
    printf '# HELP flake_walk_last_run_unix Unix time of the last run of this unit, whatever it decided.\n'
    printf '# TYPE flake_walk_last_run_unix gauge\n'
    gauge flake_walk_last_run_unix "$run_ts"
    printf '# HELP flake_walk_last_finish_unix Unix time of the last verdict (pass, partial or fail).\n'
    printf '# TYPE flake_walk_last_finish_unix gauge\n'
    gauge flake_walk_last_finish_unix "$finish_ts"
    printf '# HELP flake_walk_last_attempt_unix Unix time of the last walk that ended without a verdict (0 once a verdict exists).\n'
    printf '# TYPE flake_walk_last_attempt_unix gauge\n'
    gauge flake_walk_last_attempt_unix "$attempt_ts"
    printf '# HELP flake_walk_due_since_unix When the current tree first became due for a walk (0: nothing is due).\n'
    printf '# TYPE flake_walk_due_since_unix gauge\n'
    gauge flake_walk_due_since_unix "$due_ts"
    printf '# HELP flake_walk_last_verdict 1 for the verdict of the last finished walk.\n'
    printf '# TYPE flake_walk_last_verdict gauge\n'
    flag flake_walk_last_verdict "$finish_verdict" "pass partial fail" verdict
    printf '# HELP flake_walk_last_run_outcome 1 for what the last run of the unit decided.\n'
    printf '# TYPE flake_walk_last_run_outcome gauge\n'
    flag flake_walk_last_run_outcome "$run_outcome" "skip pass partial fail inconclusive yielded interrupted error" outcome
    printf '# HELP flake_walk_errors Error blocks in the output of the last walk that ran, by class.\n'
    printf '# TYPE flake_walk_errors gauge\n'
    printf 'flake_walk_errors{class="real"} %s\n' "$errors_real"
    printf 'flake_walk_errors{class="benign"} %s\n' "$errors_benign"
    printf 'flake_walk_errors{class="fetch"} %s\n' "$errors_fetch"
    printf '# HELP flake_walk_duration_seconds How long the last walk that ran took, in seconds.\n'
    printf '# TYPE flake_walk_duration_seconds gauge\n'
    gauge flake_walk_duration_seconds "$walk_duration"
  } >"$tmp"; then
    rm -f -- "${tmp:?}"
    return 1
  fi
  chmod 0644 "$tmp"
  mv -f "$tmp" "$prom_file" || {
    rm -f -- "${tmp:?}"
    return 1
  }
}

# Every planned exit goes through here, so the gauges are published on each.
finish() {
  local rc=$1
  trap - EXIT
  if ! publish_metrics; then
    log "ERROR: could not publish $prom_file"
    if [ "$rc" -eq 0 ]; then
      rc=2
    fi
  fi
  exit "$rc"
}

# A death errexit did not see coming publishes too.
# shellcheck disable=SC2329
on_exit() {
  finish "$?"
}

prune_logs() {
  local f ts cutoff
  cutoff=$(($(date +%s) - keep_log_days * 86400))
  for f in "$state_dir"/walk-*.log; do
    [ -e "$f" ] || continue
    ts=${f##*/walk-}
    ts=${ts%.log}
    case "$ts" in
      *[!0-9]*) continue ;;
    esac
    if [ "$ts" -lt "$cutoff" ]; then
      rm -f -- "${f:?}"
    fi
  done
}

print_error_messages() {
  local n=0 message
  while IFS= read -r message; do
    n=$((n + 1))
    if [ "$n" -gt "$max_messages" ]; then
      log "... and $((errors_real - max_messages)) more real error block(s), read $1"
      return 0
    fi
    message=${message#"${message%%[![:space:]]*}"}
    log "real error: ${message:0:300}"
  done <<<"${error_messages%$'\n'}"
}

start_walk() {
  (
    cd "$repo" || exit 111
    exec 9>&-
    exec timeout --signal=TERM --kill-after="$kill_grace" "$max_seconds" "$nix_bin" flake check --no-build --all-systems --no-write-lock-file
  ) >"$1" 2>&1 &
  walk_pid=$!
}

wait_for_walk() {
  local ticks=0 tick
  tick=$poll_seconds
  if [ "$tick" -gt 5 ]; then
    tick=5
  fi
  while process_running "$walk_pid"; do
    if [ "$interrupted" = 1 ]; then
      return
    fi
    sleep "$tick"
    ticks=$((ticks + 1))
    if [ "$interrupted" = 1 ]; then
      return
    fi
    if [ $((ticks * tick % poll_seconds)) -eq 0 ] && deploy_in_flight; then
      log "a deploy is in flight (${newest_deploy_log##*/}): stopping the walk for it"
      yielded=1
      return
    fi
  done
}

main() {
  local arg
  for arg in "$@"; do
    case "$arg" in
      --force) force_arg=1 ;;
      *) die "unknown argument '$arg' (the only one is --force)" ;;
    esac
  done
  whole_number MEM_FLOOR_KIB "$mem_floor_kib"
  whole_number MIN_INTERVAL_SEC "$min_interval"
  whole_number RETRY_SEC "$retry_after"
  whole_number MAX_INCONCLUSIVE "$max_inconclusive"
  whole_number MAX_SEC "$max_seconds"
  whole_number POLL_SEC "$poll_seconds"
  whole_number KILL_GRACE_SEC "$kill_grace"
  whole_number KEEP_LOG_DAYS "$keep_log_days"
  whole_number DEPLOY_STALE_SEC "$deploy_stale"
  [ -n "$gate" ] || die "FLAKE_WALK_GATE is unset: without the admission gate a walk never starts"
  [ -x "$gate" ] || die "admission gate $gate is not executable"
  if [[ "$nix_bin" != */* ]]; then
    nix_bin=$(command -v "$nix_bin") || die "nix binary '$nix_bin' not found on PATH"
  fi
  [ -x "$nix_bin" ] || die "nix binary '$nix_bin' is not executable"
  [ -d "$repo" ] || die "repo $repo is not a directory"
  [ -r "$psi_io" ] && [ -r "$psi_mem" ] || die "pressure sources unreadable ($psi_io, $psi_mem): the calm band cannot be judged"

  mkdir -p "$state_dir" || die "cannot create state dir $state_dir"
  exec 9>"$state_dir/lock"
  flock -n 9 || skip "another walk holds $state_dir/lock"
  read_state
  run_ts=$(date +%s)
  if [ "$since_ts" -eq 0 ]; then
    since_ts=$run_ts
    write_stamp "$state_dir/since" "$since_ts"
  fi

  local key forced=0
  key=$(tree_key) || die "$repo is not a git checkout with a HEAD"
  if [ "$force_arg" = 1 ] || [ -e "$state_dir/force" ]; then
    forced=1
  fi
  if [ "$attempt_key" != "$key" ]; then
    attempt_count=0
  fi

  # due-since ages from the moment a tree has no verdict; it is what the
  # "due for too long" alert reads.
  local line first second
  if [ "$finish_ts" -gt 0 ] && [ "$finish_key" = "$key" ]; then
    due_ts=0
    rm -f -- "${state_dir:?}/due-since"
  else
    line=$(head -n 1 "$state_dir/due-since" 2>/dev/null) || line=""
    read -r first second _ <<<"$line" || true
    due_ts=$(number_or_zero "${first:-}")
    if [ "${second:-}" != "$key" ] || [ "$due_ts" -eq 0 ]; then
      due_ts=$run_ts
      write_stamp "$state_dir/due-since" "$run_ts $key"
    fi
  fi

  if [ "$forced" = 0 ]; then
    if [ "$finish_ts" -gt 0 ] && [ "$finish_key" = "$key" ]; then
      skip "tree $key already has the verdict $finish_verdict ($(stamp_time "$finish_ts")); --force walks it again"
    fi
    if [ "$finish_ts" -gt 0 ] && [ $((run_ts - finish_ts)) -lt "$min_interval" ]; then
      skip "the last walk finished $(minutes $((run_ts - finish_ts))) min ago ($finish_verdict); the next one is due in $(minutes $((min_interval - (run_ts - finish_ts)))) min"
    fi
    if [ "$attempt_ts" -gt 0 ] && [ $((run_ts - attempt_ts)) -lt "$retry_after" ]; then
      skip "the last attempt ended $attempt_outcome $(minutes $((run_ts - attempt_ts))) min ago; the next try is in $(minutes $((retry_after - (run_ts - attempt_ts)))) min"
    fi
    if [ "$attempt_ts" -gt 0 ] && [ "$attempt_count" -ge "$max_inconclusive" ]; then
      skip "tree $key used up its $max_inconclusive attempts without a verdict (last: $attempt_outcome); it waits for a tree change or --force"
    fi
  fi
  if [ "$forced" = 1 ]; then
    rm -f -- "${state_dir:?}/force"
  fi

  local mem
  mem=$(mem_available_kib) || mem=""
  case "$mem" in
    '' | *[!0-9]*) die "MemAvailable is not readable in $meminfo" ;;
  esac
  if [ "$mem" -lt "$mem_floor_kib" ]; then
    skip "MemAvailable is $((mem / 1024)) MiB, under the $((mem_floor_kib / 1024)) MiB floor"
  fi
  if deploy_in_flight; then
    skip "a deploy is in flight (${newest_deploy_log##*/}); the walk never competes with a deploy"
  fi

  # The gate fails open on an input it cannot read, so the inputs are
  # checked here first. Its audit log lives in the state dir: the unit's
  # home is read-only.
  local gate_out="" gate_rc=0
  gate_out=$(env -u ADMISSION_GATE_FORCE REAL_NIX="$(type -P true)" PSI_IO_SRC="$psi_io" PSI_MEM_SRC="$psi_mem" AUDIT_LOG="$state_dir/admission-gate-audit.log" "$gate" flake check 2>&1) || gate_rc=$?
  if [ "$gate_rc" -ne 0 ]; then
    skip "admission gate refused: ${gate_out//$'\n'/ }"
  fi

  local log_file="$state_dir/walk-$run_ts.log" started=$run_ts verdict="" end_key
  write_stamp "$state_dir/last-attempt" "$run_ts $key incomplete $attempt_count"
  log "walking $repo (tree $key, forced=$forced); nix output goes to $log_file"
  trap on_signal TERM INT HUP
  start_walk "$log_file"
  wait_for_walk
  if [ "$yielded" = 1 ] || [ "$interrupted" = 1 ]; then
    stop_walk
  fi
  walk_rc=0
  wait "$walk_pid" || walk_rc=$?
  walk_pid=0
  trap - TERM INT HUP
  walk_duration=$(($(date +%s) - started))
  classify "$log_file"

  if [ "$yielded" = 1 ]; then
    verdict=yielded
  elif [ "$interrupted" = 1 ]; then
    verdict=interrupted
  elif [ "$errors_real" -gt 0 ]; then
    verdict=fail
  elif [ "$walk_rc" -eq 0 ]; then
    verdict=pass
  elif [ "$walk_rc" -gt 128 ] || [ "$walk_rc" -eq 124 ]; then
    # timeout's 124, or a signal: 128 + n. Killed, not judged.
    verdict=inconclusive
    attempt_outcome=killed
  elif [ "$errors_benign" -gt 0 ]; then
    verdict=partial
  elif [ "$errors_fetch" -gt 0 ]; then
    verdict=inconclusive
    if matches "$error_fetch_text" '--no-write-lock-file|flake\.lock|lock file|locked [Ff]lake'; then
      attempt_outcome=lock
    else
      attempt_outcome=fetch
    fi
  else
    verdict=inconclusive
    attempt_outcome="exit-$walk_rc"
  fi

  case "$verdict" in
    pass | partial | fail)
      finish_ts=$(date +%s)
      finish_verdict=$verdict
      finish_key=$key
      write_stamp "$state_dir/last-finish" "$finish_ts $verdict $key"
      rm -f -- "${state_dir:?}/last-attempt"
      attempt_ts=0
      attempt_outcome=""
      attempt_count=0
      ;;
    inconclusive)
      attempt_ts=$(date +%s)
      attempt_count=$((attempt_count + 1))
      write_stamp "$state_dir/last-attempt" "$attempt_ts $key $attempt_outcome $attempt_count"
      ;;
    *)
      rm -f -- "${state_dir:?}/last-attempt"
      attempt_ts=0
      attempt_outcome=""
      ;;
  esac
  run_outcome=$verdict
  prune_logs

  end_key=$(tree_key) || end_key="?"
  if [ "$end_key" != "$key" ]; then
    log "the tree changed during the walk (walked $key, now $end_key); the new tree is due at a later tick"
  fi

  log "VERDICT $verdict: nix exited $walk_rc after $walk_duration s, $errors_real real, $errors_benign benign and $errors_fetch fetch error block(s) (tree $key, forced=$forced)"
  print_error_messages "$log_file"
  case "$verdict" in
    pass)
      finish 0
      ;;
    partial)
      log "partial: $errors_benign block(s) could not be evaluated; read $log_file"
      finish 0
      ;;
    fail)
      log "FAIL: fix the error above and commit; the new tree is walked at a later tick (or now: touch $state_dir/force and start the unit)"
      finish 1
      ;;
    inconclusive)
      log "INCONCLUSIVE ($attempt_outcome, attempt $attempt_count of $max_inconclusive): nothing was learned about the flake; read $log_file"
      finish 1
      ;;
    yielded)
      log "yielded: the walk stopped for the deploy; the tree stays due"
      finish 0
      ;;
    interrupted)
      log "interrupted: the unit was stopped; the tree stays due"
      finish 0
      ;;
    *)
      die "unknown verdict '$verdict'"
      ;;
  esac
}

trap on_exit EXIT
main "$@"
