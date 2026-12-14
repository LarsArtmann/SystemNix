#!/usr/bin/env bash
# parca-metrics — textfile collector for the Parca continuous-profiling stack
# (modules/nixos/services/parca.nix, runbook docs/services/parca.md).
#
# Emits:
#   parca_profile_fresh{window="10m"}   1 when the server holds at least one
#                                       process label for the last 10 minutes
#   parca_state_bytes{kind="blocks"}    profile blocks on disk
#   parca_state_bytes{kind="debuginfo"} stored debuginfo objects
#   parca_state_bytes{kind="metastore"} the server's label index (badger)
#   parca_state_bytes{kind="wal"}       write-ahead log of unflushed samples
#   parca_debuginfo_build_ids           stored debuginfo objects
#
# A profiling stack that stopped sampling looks exactly like a quiet host,
# so freshness is the gauge that matters. Everything is read from the
# server's loopback API and its state directory; nothing here needs root.
# The port number arrives in PARCA_ADDR because lib/ports.nix owns it.

out_dir="${PARCA_METRICS_DIR:?PARCA_METRICS_DIR (node_exporter textfile directory) is required}"
addr="${PARCA_ADDR:?PARCA_ADDR (Parca server host:port) is required}"
state_dir="${PARCA_STATE_DIR:?PARCA_STATE_DIR (Parca bucket directory) is required}"
# The server's --storage-path: metastore and write-ahead log live there,
# outside the bucket. Unset = those two gauges are emitted as 0.
storage_dir="${PARCA_STORAGE_DIR:-}"

body="$(mktemp)"
out="$(mktemp -p "$out_dir")"
trap 'rm -f "$body" "$out"' EXIT

now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
since="$(date -u -d '10 minutes ago' +%Y-%m-%dT%H:%M:%SZ)"

# The whole body is read into a file before it is matched: a `curl | grep -q`
# pipe dies of SIGPIPE under pipefail once the body outgrows the pipe buffer.
fresh=0
if curl --fail --silent --max-time 20 --output "$body" \
  "http://${addr}/api/profiles/labels/comm/values?start=${since}&end=${now}"; then
  # Whitespace is dropped before matching, so a compact and a pretty-printed
  # gateway answer read the same.
  if gawk '{ line = $0; gsub(/[ \t]/, "", line); if (index(line, "\"labelValues\":[\"")) found = 1 } END { exit !found }' "$body"; then
    fresh=1
  fi
fi

blocks_bytes=0
debuginfo_bytes=0
build_ids=0
if [ -d "${state_dir}/blocks" ]; then
  blocks_bytes="$(du -s -B1 "${state_dir}/blocks" | gawk '{print $1}')"
fi
if [ -d "${state_dir}/debuginfo" ]; then
  debuginfo_bytes="$(du -s -B1 "${state_dir}/debuginfo" | gawk '{print $1}')"
  build_ids="$(find "${state_dir}/debuginfo" -mindepth 1 -maxdepth 1 -type d | wc -l)"
fi
metastore_bytes=0
wal_bytes=0
if [ -n "${storage_dir}" ]; then
  if [ -d "${storage_dir}/metastore" ]; then
    metastore_bytes="$(du -s -B1 "${storage_dir}/metastore" | gawk '{print $1}')"
  fi
  if [ -d "${storage_dir}/databases" ]; then
    wal_bytes="$(du -s -B1 "${storage_dir}/databases" | gawk '{print $1}')"
  fi
fi

{
  printf '# HELP parca_profile_fresh 1 when the Parca server holds process labels for the last 10 minutes (parca-agent is delivering).\n'
  printf '# TYPE parca_profile_fresh gauge\n'
  printf 'parca_profile_fresh{window="10m"} %s\n' "$fresh"
  printf '# HELP parca_state_bytes Bytes used by the Parca profile store, by kind.\n'
  printf '# TYPE parca_state_bytes gauge\n'
  printf 'parca_state_bytes{kind="blocks"} %s\n' "$blocks_bytes"
  printf 'parca_state_bytes{kind="debuginfo"} %s\n' "$debuginfo_bytes"
  printf 'parca_state_bytes{kind="metastore"} %s\n' "$metastore_bytes"
  printf 'parca_state_bytes{kind="wal"} %s\n' "$wal_bytes"
  printf '# HELP parca_debuginfo_build_ids Stored debuginfo objects (one per binary build ID).\n'
  printf '# TYPE parca_debuginfo_build_ids gauge\n'
  printf 'parca_debuginfo_build_ids %s\n' "$build_ids"
} >"$out"

chmod 0644 "$out"
mv -f "$out" "${out_dir}/parca.prom"
