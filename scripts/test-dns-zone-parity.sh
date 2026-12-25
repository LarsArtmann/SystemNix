#!/usr/bin/env bash
# Fixture selftest for scripts/dns-zone-parity.sh. Pins its contracts with a
# fake dig on PATH, so it needs no network and no resolver:
#   leg 1: every resolver answers the same          → rc 0, no DIFF line
#   leg 2: one resolver seeded to differ            → rc 1, that name is DIFF
#   leg 3: --names-from-manifest with no manifest   → WARN line, rc 0
#   leg 4: a manifest fixture contributes its subdomains and the apex
#   leg 5: an unknown argument                       → rc 2
#   leg 6: AAAA (two records, sorted), PTR and TXT (three strings) are read
#          from the answer section; an empty answer prints NOERROR with no data
#   leg 7: a resolver that does not answer          → NOANSWER, rc 1, DIFF
#   leg 8: NXDOMAIN on every resolver               → same answer, OK
#   leg 9: --loop prints one verdict line per round, keeps the rounds in a log
#          file, and exits 1 when any round differed
set -euo pipefail

PARITY="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/dns-zone-parity.sh"
WORK="$(mktemp -d dns-zone-parity-selftest.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

pass=0
fail=0
ok() {
  pass=$((pass + 1))
  printf 'PASS: %s\n' "$*"
}
bad() {
  fail=$((fail + 1))
  printf 'FAIL: %s\n' "$*"
}
count_of() { grep -o "$1" | wc -l; }

# Fake dig: the answer follows the name and the query type, so every
# "resolver" agrees unless an environment variable seeds a difference:
# FAKE_DIFF_RESOLVER answers forgejo's A record with another address,
# FAKE_DEAD_RESOLVER prints nothing and fails, like a timed-out server.
mkdir -p "$WORK/bin"
cat >"$WORK/bin/dig" <<'FAKE'
#!/usr/bin/env bash
resolver="" name="" qtype=""
for arg in "$@"; do
  case "$arg" in
    @*) resolver="${arg#@}" ;;
    +*) ;;
    *) if [ -z "$name" ]; then name="$arg"; else qtype="$arg"; fi ;;
  esac
done
[ -n "$qtype" ] || qtype=A
if [ -n "${FAKE_DEAD_RESOLVER:-}" ] && [ "$resolver" = "$FAKE_DEAD_RESOLVER" ]; then
  printf ';; connection timed out; no servers could be reached\n' >&2
  exit 1
fi
status=NOERROR
answer=""
case "$name" in
  forgejo.home.lan)
    case "$qtype" in
      A)
        answer="forgejo.home.lan. 3600 IN A 192.168.1.150"
        if [ "$resolver" = "${FAKE_DIFF_RESOLVER:-}" ]; then answer="forgejo.home.lan. 3600 IN A 192.168.1.151"; fi
        ;;
      SRV) answer="forgejo.home.lan. 3600 IN SRV 0 5 443 forgejo.home.lan." ;;
    esac
    ;;
  auth.home.lan)
    case "$qtype" in
      AAAA) answer=$'auth.home.lan. 3600 IN AAAA fd00::2\nauth.home.lan. 3600 IN AAAA fd00::1' ;;
      PTR) answer="1.0.0.10.in-addr.arpa. 3600 IN PTR auth.home.lan." ;;
      TXT) answer='auth.home.lan. 3600 IN TXT "v=spf1" "mx" "-all"' ;;
    esac
    ;;
  # kaby.home.lan: NOERROR with no answer section (NODATA) for every type
  broadwell.home.lan) status=NXDOMAIN ;;
esac
printf ';; ->>HEADER<<- opcode: QUERY, status: %s, id: 1\n;; QUESTION SECTION:\n;%s IN %s\n;; ANSWER SECTION:\n%s\n' "$status" "$name" "$qtype" "$answer"
FAKE
chmod +x "$WORK/bin/dig"
export PATH="$WORK/bin:$PATH"

out="$WORK/leg1.out"
if "$PARITY" --names forgejo.home.lan,auth.home.lan --types A,SRV >"$out" 2>&1; then
  ok "leg 1 (identical resolvers): rc 0"
else
  bad "leg 1 (identical resolvers): rc $?"
fi
if grep -q '| DIFF$' "$out"; then bad "leg 1: a DIFF line was printed"; else ok "leg 1: no DIFF line"; fi
if [ "$(grep -c '| OK$' "$out")" -eq 4 ]; then ok "leg 1: four OK lines (2 names x 2 types)"; else bad "leg 1: expected four OK lines"; fi

out="$WORK/leg2.out"
rc=0
FAKE_DIFF_RESOLVER=127.0.0.1 "$PARITY" --names forgejo.home.lan,auth.home.lan --types A >"$out" 2>&1 || rc=$?
if [ "$rc" -eq 1 ]; then ok "leg 2 (seeded diff): rc 1"; else bad "leg 2 (seeded diff): rc $rc"; fi
if grep -q '^forgejo.home.lan A .*| DIFF$' "$out"; then ok "leg 2: forgejo is the DIFF"; else bad "leg 2: forgejo not reported as DIFF"; fi
if grep -q '^auth.home.lan A .*| OK$' "$out"; then ok "leg 2: auth still OK"; else bad "leg 2: auth not OK"; fi
if [ "$(grep -c 'WARN' "$out")" -eq 0 ]; then ok "leg 2: no WARN"; else bad "leg 2: unexpected WARN"; fi

out="$WORK/leg3.out"
rc=0
SYSTEMNIX_MANIFEST="$WORK/absent.json" "$PARITY" --names forgejo.home.lan --types A --names-from-manifest >"$out" 2>&1 || rc=$?
if [ "$rc" -eq 0 ]; then ok "leg 3 (absent manifest): rc 0"; else bad "leg 3 (absent manifest): rc $rc"; fi
if [ "$(grep -c 'WARN: integration manifest' "$out")" -eq 1 ]; then ok "leg 3: one WARN names the manifest"; else bad "leg 3: WARN line missing or repeated"; fi

cat >"$WORK/manifest.json" <<'JSON'
{"domain":"home.lan","ports":{},"services":{"cv":{"subdomain":"cv","checks":[]},"worker":{"subdomain":null}}}
JSON
out="$WORK/leg4.out"
if SYSTEMNIX_MANIFEST="$WORK/manifest.json" "$PARITY" --names forgejo.home.lan --types A --names-from-manifest >"$out" 2>&1; then
  ok "leg 4 (manifest fixture): rc 0"
else
  bad "leg 4 (manifest fixture): rc $?"
fi
for expected in cv.home.lan home.lan forgejo.home.lan; do
  if grep -q "^$expected A " "$out"; then ok "leg 4: $expected checked"; else bad "leg 4: $expected missing"; fi
done
if grep -q 'worker' "$out"; then bad "leg 4: an entry without subdomain was checked"; else ok "leg 4: entry without subdomain skipped"; fi
if grep -q 'SUMMARY: 3 name(s), 3 resolver(s), 0 DIFF' "$out"; then ok "leg 4: summary counts"; else bad "leg 4: summary line wrong"; fi

rc=0
"$PARITY" --bogus >/dev/null 2>&1 || rc=$?
if [ "$rc" -eq 2 ]; then ok "leg 5 (unknown argument): rc 2"; else bad "leg 5 (unknown argument): rc $rc"; fi

out="$WORK/leg6.out"
if "$PARITY" --names auth.home.lan,kaby.home.lan --types AAAA,PTR,TXT >"$out" 2>&1; then
  ok "leg 6 (typed answers): rc 0"
else
  bad "leg 6 (typed answers): rc $?"
fi
n="$(grep '^auth.home.lan AAAA ' "$out" | count_of 'NOERROR|AAAA fd00::1;AAAA fd00::2;')"
if [ "$n" -eq 3 ]; then ok "leg 6: two AAAA records, sorted, on three resolvers"; else bad "leg 6: AAAA records read wrong ($n)"; fi
n="$(grep '^auth.home.lan TXT ' "$out" | count_of 'TXT "v=spf1" "mx" "-all";')"
if [ "$n" -eq 3 ]; then ok "leg 6: a TXT record with three strings"; else bad "leg 6: TXT record read wrong ($n)"; fi
n="$(grep '^auth.home.lan PTR ' "$out" | count_of 'PTR auth.home.lan.;')"
if [ "$n" -eq 3 ]; then ok "leg 6: a PTR record"; else bad "leg 6: PTR record read wrong ($n)"; fi
n="$(grep '^kaby.home.lan TXT ' "$out" | count_of '\[NOERROR|\]')"
if [ "$n" -eq 3 ] && grep -q '^kaby.home.lan TXT .*| OK$' "$out"; then ok "leg 6: an empty answer is NOERROR without data"; else bad "leg 6: empty answer read wrong ($n)"; fi
if [ "$(grep -c '| OK$' "$out")" -eq 6 ]; then ok "leg 6: six OK lines"; else bad "leg 6: expected six OK lines"; fi

out="$WORK/leg7.out"
rc=0
FAKE_DEAD_RESOLVER=192.168.1.151 "$PARITY" --names forgejo.home.lan --types A >"$out" 2>&1 || rc=$?
if [ "$rc" -eq 1 ]; then ok "leg 7 (silent resolver): rc 1"; else bad "leg 7 (silent resolver): rc $rc"; fi
if grep -q '^forgejo.home.lan A .*192\.168\.1\.151=\[NOANSWER|\].*| DIFF$' "$out"; then ok "leg 7: the silent resolver prints NOANSWER and the name is DIFF"; else bad "leg 7: NOANSWER line missing"; fi
if grep -q 'connection timed out' "$out"; then bad "leg 7: dig's error text leaked into the matrix"; else ok "leg 7: nothing of dig's error text in the matrix"; fi

out="$WORK/leg8.out"
if "$PARITY" --names broadwell.home.lan --types A >"$out" 2>&1; then
  ok "leg 8 (NXDOMAIN everywhere): rc 0"
else
  bad "leg 8 (NXDOMAIN everywhere): rc $?"
fi
if grep -q '^broadwell.home.lan A .*NXDOMAIN|.*| OK$' "$out"; then ok "leg 8: NXDOMAIN is an answer that can agree"; else bad "leg 8: NXDOMAIN line wrong"; fi

mkdir -p "$WORK/logs"
out="$WORK/leg9a.out"
rc=0
DNS_PARITY_LOG_DIR="$WORK/logs" "$PARITY" --names forgejo.home.lan --types A --loop 1 >"$out" 2>&1 || rc=$?
if [ "$rc" -eq 0 ]; then ok "leg 9 (loop, clean): rc 0"; else bad "leg 9 (loop, clean): rc $rc"; fi
if [ "$(grep -c '^[0-9:]\{8\} OK (log: '"$WORK"'/logs/parity-loop-[0-9-]*\.log)$' "$out")" -eq 1 ]; then ok "leg 9: one verdict line names the log"; else bad "leg 9: verdict line missing or wrong"; fi
if [ "$(find "$WORK/logs" -maxdepth 1 -name 'parity-loop-*.log' | grep -c .)" -eq 1 ] && grep -q '^SUMMARY: 1 name(s), 3 resolver(s), 0 DIFF$' "$WORK"/logs/*.log; then
  ok "leg 9: the rounds are in the log file"
else
  bad "leg 9: log file missing or without a summary"
fi
out="$WORK/leg9b.out"
rc=0
FAKE_DIFF_RESOLVER=127.0.0.1 DNS_PARITY_LOG_DIR="$WORK/logs" "$PARITY" --names forgejo.home.lan --types A --loop 1 >"$out" 2>&1 || rc=$?
if [ "$rc" -eq 1 ] && grep -q '^[0-9:]\{8\} DIFF (log: ' "$out"; then ok "leg 9 (loop, seeded diff): rc 1 and a DIFF verdict"; else bad "leg 9 (loop, seeded diff): rc $rc"; fi

printf 'dns-zone-parity selftest: %s passed, %s failed\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then exit 0; fi
exit 1
