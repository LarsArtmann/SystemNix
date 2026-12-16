# bank-sync sync-state verdict (2026-12-16) — sourced by
# scripts/post-deploy-check.sh and pinned by
# scripts/test-bank-sync-sync-state.sh (flake check
# bank-sync-sync-state-selftest), so every verdict leg is fixture-proven.
#
# Why the deploy does not read the since-start counter: the dashboard can be
# green while every sync cycle fails (2026-08: 129 consecutive sync errors, 0
# transactions), so a guard is needed; but a deploy does NOT restart bank-sync,
# so after ONE storm-time failure the counter stayed above zero and every later
# deploy failed this leg (2026-12-16 10:42: exit 3 on 4 errors while the
# service had recovered by itself 30 minutes after each failure). The live
# state decides instead:
#   clean            sync_errors_total is 0 and no provider is failing
#   recovered         errors were counted, but every provider is at 0
#                    consecutive failures: nothing is failing now
#   storage-timeouts a provider is ONE failure deep and every logged cause is a
#                    storage timeout (SQLITE_BUSY, database is locked, a
#                    deadline or its canceled child: the HDD pool under an
#                    I/O storm), i.e. an isolated failure in its backoff
#   failing          the sustained-failure sentinel is set, a provider is two
#                    or more failures deep, the provider depth is unreadable,
#                    a cause is something else (a token, an auth rejection),
#                    or the metrics are unreadable
#
# Requires only sed/sort/head/grep on PATH. Prints one line, returns 0.
# shellcheck shell=bash disable=SC2034  # sourced, never executed

bank_sync_sync_state() {
  local metrics=$1 causes=$2
  local errors sustained worst other last
  errors="$(sed -n 's/^bank_sync_sync_errors_total \([0-9]*\).*/\1/p' <<<"$metrics" | head -1)"
  sustained="$(sed -n 's/^bank_sync_sync_sustained_failure \([0-9]*\).*/\1/p' <<<"$metrics" | head -1)"
  worst="$(sed -n 's/^bank_sync_sync_consecutive_failures{[^}]*} \([0-9]*\).*/\1/p' <<<"$metrics" | sort -n | tail -1)"
  # With no per-provider line the depth is UNKNOWN, never 0: "at most one
  # deep" is then a claim nothing measured.
  providers="$(sed -n '/^bank_sync_sync_consecutive_failures{/p' <<<"$metrics" | grep -c . || true)"

  if [ -z "$errors" ]; then
    printf 'failing metrics lack bank_sync_sync_errors_total\n'
    return 0
  fi
  if [ "$errors" -eq 0 ] && [ "${worst:-0}" -eq 0 ]; then
    printf 'clean\n'
    return 0
  fi
  if [ "${providers:-0}" -eq 0 ]; then
    printf 'failing %s failed cycle(s) since the last start and no bank_sync_sync_consecutive_failures line to say how deep the providers are\n' "$errors"
    return 0
  fi
  if [ "${worst:-0}" -eq 0 ]; then
    printf 'recovered %s failed cycle(s) since the last start and none failing now: every provider is at 0 consecutive failures\n' "$errors"
    return 0
  fi
  if [ "${sustained:-0}" -eq 1 ] || [ "${worst:-0}" -ge 2 ]; then
    printf 'failing %s failed cycle(s) since the last start, worst provider %s consecutive failure(s) deep, sustained_failure=%s\n' \
      "$errors" "${worst:-0}" "${sustained:-unknown}"
    return 0
  fi
  other="$(grep -v -i -E 'database is locked|SQLITE_BUSY|context deadline exceeded|status probe exceeded deadline|context canceled' <<<"$causes" || true)"
  if [ -n "$causes" ] && [ -z "$other" ]; then
    last="$(printf '%s\n' "$causes" | tail -1)"
    printf 'storage-timeouts %s failed cycle(s) since the last start, every one an isolated storage timeout on the HDD pool (I/O-storm class); every provider at most 1 failure deep; last cause: %s\n' "$errors" "$last"
    return 0
  fi
  if [ -z "$causes" ]; then
    last="(no cause logged in the window: journalctl -u bank-sync -n 100)"
  else
    last="$(printf '%s\n' "$other" | tail -1)"
  fi
  printf 'failing %s failed cycle(s) since the last start, a cause that is not a storage timeout: %s\n' "$errors" "$last"
}
