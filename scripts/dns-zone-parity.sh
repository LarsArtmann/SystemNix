#!/usr/bin/env bash
# dns-zone-parity.sh — prove that every resolver of the LAN serves the local
# zone identically. checks.dns-zone-parity proves that both hosts DERIVE the
# same records; this script proves what is SERVED, from a LAN client's seat.
#
# Name source (stated here so nobody re-derives it): --names-from-manifest
# reads the subdomains THIS generation exposes from the integration manifest
# (the manifest bridge; SYSTEMNIX_MANIFEST or /etc/systemnix/integration-manifest.json)
# and suffixes each with the manifest's domain, plus the apex. An absent or
# unparseable manifest is one WARN and then the default names are used (the
# degrade contract of scripts/lib/integration-manifest-loader.sh: an older
# generation must never fail a battery, and nothing is skipped silently).
#
# Resolvers are addresses only, never host:port literals (the eval-time
# script-port-audit reads scripts/). The three defaults are the VRRP address,
# loopback and the failover peer; they mirror the addresses declared in
# platforms/nixos/system/dns-blocker-config.nix and platforms/nixos/rpi3/.
#
# Exit codes: 0 = every resolver answered the same (a missing manifest is a
# WARN); 1 = at least one DIFF, in one run or in any round of a --loop drill;
# 2 = usage error.
set -euo pipefail

DEFAULT_RESOLVERS="192.168.1.53,127.0.0.1,192.168.1.151"
DEFAULT_TYPES="A,AAAA,SRV,PTR,TXT"
DEFAULT_NAMES="forgejo.home.lan,auth.home.lan,immich.home.lan,kaby.home.lan,broadwell.home.lan,rpi3-dns.home.lan,lan-router.home.lan,home.lan"
MANIFEST_PATH="${SYSTEMNIX_MANIFEST:-/etc/systemnix/integration-manifest.json}"
LOG_DIR="${DNS_PARITY_LOG_DIR:-$HOME/.cache/local-dns}"

usage() {
  sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
}

resolvers="$DEFAULT_RESOLVERS"
types="$DEFAULT_TYPES"
names="$DEFAULT_NAMES"
use_manifest=false
loop_seconds=0

while [ $# -gt 0 ]; do
  case "$1" in
  --resolvers)
    resolvers="${2:-}"
    shift 2
    ;;
  --types)
    types="${2:-}"
    shift 2
    ;;
  --names)
    names="${2:-}"
    shift 2
    ;;
  --names-from-manifest)
    use_manifest=true
    shift
    ;;
  --manifest)
    MANIFEST_PATH="${2:-}"
    shift 2
    ;;
  --loop)
    loop_seconds="${2:-0}"
    shift 2
    ;;
  -h | --help) usage ;;
  *)
    printf 'unknown argument: %s\n\n' "$1" >&2
    usage
    ;;
  esac
done

split() {
  # "a,b,c" on stdin, one item per line, empty items dropped.
  tr ',' '\n' | sed '/^$/d'
}

manifest_is_readable() {
  [ -r "$MANIFEST_PATH" ] &&
    jq -e '(.domain | type == "string") and (.services | type == "object")' <"$MANIFEST_PATH" >/dev/null 2>&1
}

manifest_names() {
  # One "<subdomain>.<domain>" per service that exposes a subdomain.
  local domain
  domain="$(jq -r '.domain' <"$MANIFEST_PATH")" || return 1
  jq -r --arg d "$domain" '.services | to_entries[] | select(.value.subdomain != null) | "\(.value.subdomain).\($d)"' <"$MANIFEST_PATH" || return 1
  printf '%s\n' "$domain"
}

query() {
  # query <resolver> <name> <type> → "<rcode>|<sorted answer data>"
  local resolver="$1" name="$2" qtype="$3" out rcode answers
  out="$(dig "@$resolver" "$name" "$qtype" +noall +answer +comments +time=3 +tries=1 2>&1)" || true
  rcode="$(printf '%s\n' "$out" | sed -n 's/.*status: \([A-Z]*\).*/\1/p' | head -1)"
  answers="$(printf '%s\n' "$out" |
    awk '$3 == "IN" { data = ""; for (i = 5; i <= NF; i++) data = data (i > 5 ? " " : "") $i; print $4 " " data }' |
    sort | tr '\n' ';')"
  if [ -z "$rcode" ]; then rcode="NOANSWER"; fi
  printf '%s|%s' "$rcode" "$answers"
}

compare_name() {
  # compare_name <name> → one line per type; returns 1 when any resolver differs.
  local name="$1" qtype resolver first current diff verdict line
  for qtype in $(printf '%s' "$types" | split); do
    first=""
    diff=false
    line=""
    for resolver in $(printf '%s' "$resolvers" | split); do
      current="$(query "$resolver" "$name" "$qtype")"
      if [ -z "$line" ]; then first="$current"; fi
      if [ "$current" != "$first" ]; then diff=true; fi
      line="$line $resolver=[$current]"
    done
    if [ "$diff" = true ]; then verdict=DIFF; else verdict=OK; fi
    printf '%s %-5s |%s | %s\n' "$name" "$qtype" "$line" "$verdict"
    if [ "$diff" = true ]; then return 1; fi
  done
  return 0
}

run_once() {
  # run_once → the matrix and a summary; returns 1 on any DIFF.
  local all_names="$names" manifest_list item diffs=0 count
  if [ "$use_manifest" = true ]; then
    if manifest_is_readable && manifest_list="$(manifest_names)" && [ -n "$manifest_list" ]; then
      all_names="$(printf '%s\n%s\n' "$all_names" "$manifest_list" | sed '/^$/d' | sort -u | tr '\n' ',')"
    else
      printf 'WARN: integration manifest %s absent, unparseable or without subdomains — checking the default names only\n' "$MANIFEST_PATH"
    fi
  fi
  count=0
  for item in $(printf '%s' "$all_names" | split); do
    count=$((count + 1))
    compare_name "$item" || diffs=$((diffs + 1))
  done
  printf 'SUMMARY: %s name(s), %s resolver(s), %s DIFF\n' "$count" "$(printf '%s' "$resolvers" | split | grep -c .)" "$diffs"
  if [ "$diffs" -eq 0 ]; then return 0; fi
  return 1
}

main() {
  local deadline log state worst=0
  if [ "$loop_seconds" -eq 0 ]; then
    run_once
    return $?
  fi
  mkdir -p "$LOG_DIR"
  log="$LOG_DIR/parity-loop-$(date +%Y%m%d-%H%M%S).log"
  deadline=$((SECONDS + loop_seconds))
  while [ "$SECONDS" -lt "$deadline" ]; do
    state=DIFF
    run_once >>"$log" 2>&1 && state=OK
    [ "$state" = OK ] || worst=1
    printf '%s %s (log: %s)\n' "$(date '+%H:%M:%S')" "$state" "$log"
    sleep 5
  done
  # The drill's verdict is the worst round, so a caller can gate on it.
  return "$worst"
}

main
