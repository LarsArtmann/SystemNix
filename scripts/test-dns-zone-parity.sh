#!/usr/bin/env bash
# Fixture selftest for scripts/dns-zone-parity.sh. Pins three contracts with a
# fake dig on PATH, so it needs no network and no resolver:
#   leg 1: every resolver answers the same          → rc 0, no DIFF line
#   leg 2: one resolver seeded to differ            → rc 1, that name is DIFF
#   leg 3: --names-from-manifest with no manifest   → WARN line, rc 0
# and leg 4: a manifest fixture contributes its subdomains and the apex.
set -euo pipefail

PARITY="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/dns-zone-parity.sh"
WORK="$(mktemp -d dns-zone-parity-selftest.XXXXXX)"
trap 'rm -rf "$WORK"' EXIT

pass=0
fail=0
ok() { pass=$((pass + 1)); printf 'PASS: %s\n' "$*"; }
bad() { fail=$((fail + 1)); printf 'FAIL: %s\n' "$*"; }
rc=0

# Fake dig: answers from the name alone, so every "resolver" agrees, unless
# FAKE_DIFF_RESOLVER names the resolver that must answer forgejo differently.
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
status=NOERROR
answer=""
case "$name" in
  forgejo.home.lan)
    answer="forgejo.home.lan. 3600 IN A 192.168.1.150"
    if [ "$resolver" = "${FAKE_DIFF_RESOLVER:-}" ]; then answer="forgejo.home.lan. 3600 IN A 192.168.1.151"; fi ;;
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

printf 'dns-zone-parity selftest: %s passed, %s failed\n' "$pass" "$fail"
if [ "$fail" -eq 0 ]; then exit 0; fi
exit 1
