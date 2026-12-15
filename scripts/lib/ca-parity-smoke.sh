#!/usr/bin/env bash
# dnsblockd CA parity smoke — post-deploy §22 (fixture-tested by
# scripts/test-ca-parity-smoke.sh, which the checks.dnsblockd-ca-parity-selftest
# flake check runs against REAL openssl certs).
#
# The same CA exists twice by necessity: a PEM inlined into
# security.pki.certificates (platforms/nixos/system/dns-blocker-config.nix)
# so this host trusts it, and the sops secret the dnsblockd block-page proxy
# terminates TLS with. Parity was verified byte-identical 2026-10-28 and was
# enforced by NOTHING — a CA rotation that touches one side and not the other
# silently breaks browser trust, and with it the ADR-0018 scoped
# filter-proxy, which only works while devices trust that CA.
#
# Verdicts (each a distinct real failure mode):
#   sops CA unreadable            -> SKIP (sops not rendered / not provisioned)
#   trust bundle unreadable       -> SKIP (no system store)
#   sops file is not a PEM cert   -> FAIL (the proxy has no usable serving CA)
#   a DIFFERENT dnsblockd-CA      -> FAIL (a retired key keeps trust, so a
#                                   leaked old key still MITMs)
#   no copy of the served CA      -> FAIL (clients cannot verify what is served)
#   identical + <90d to expiry    -> WARN (silent trust cliff)
#   identical, one copy           -> PASS
#   identical, 1 plain + 1 TRUSTED-> PASS (the DOCUMENTED nixpkgs steady state:
#                                   buildcatrust emits each
#                                   security.pki.certificates entry as a plain
#                                   block plus a p11-kit TRUSTED block holding
#                                   the same DER with trust rules appended)
#   identical, any other shape    -> WARN (a REAL second writer: two plain
#                                   copies, two TRUSTED ones, three or more —
#                                   docs/services/dnsblockd.md
#                                   'duplicate-counter')
#
# A COPY COUNT alone cannot separate the documented steady state from a second
# writer (2 is both), so the verdict classifies the SHAPE. The two halves of one
# entry share the certificate's DER and therefore its base64 body, which is the
# identity token this probe counts; a second writer adds a copy that pair does
# not explain.
#
# Callers provide the verdict callbacks (single message argument, held in
# VARIABLES naming the command — `CA_PASS=report_pass` — never in functions):
#   CA_PASS CA_FAIL CA_WARN CA_SKIP
# and optionally CA_PARITY_BUNDLE / CA_PARITY_SOPS paths, so fixtures can
# drive canned bundles without touching the live trust store.

dnsblockd_ca_parity_smoke() {
  local bundle="${CA_PARITY_BUNDLE:-/etc/ssl/certs/ca-certificates.crt}"
  local sops_ca="${CA_PARITY_SOPS:-/run/secrets/dnsblockd_ca_cert}"
  local sops_fp tmp all dir entries matches foreign meta fp token
  local shape plain trusted copies

  if [ ! -r "$sops_ca" ]; then
    "$CA_SKIP" "dnsblockd CA parity - ${sops_ca} not readable (sops not rendered / dnsblockd not provisioned)"
    return 0
  fi
  if [ ! -r "$bundle" ]; then
    "$CA_SKIP" "dnsblockd CA parity - ${bundle} not readable (no system trust bundle)"
    return 0
  fi
  if ! sops_fp="$(openssl x509 -in "$sops_ca" -noout -fingerprint -sha256 2>/dev/null | cut -d= -f2)" || [ -z "$sops_fp" ]; then
    "$CA_FAIL" "dnsblockd CA parity - ${sops_ca} is not a parseable PEM certificate (the proxy has no usable serving CA)"
    return 0
  fi

  # Identity token: the first 40 base64 characters of the CA's DER. buildcatrust
  # writes the plain BEGIN CERTIFICATE block and, beside it, a BEGIN TRUSTED
  # CERTIFICATE block that re-encodes the SAME DER with the p11-kit trust rules
  # appended, so both bodies start with these characters and one token
  # recognises either half.
  token="$(openssl x509 -in "$sops_ca" -outform DER 2>/dev/null | base64 | tr -d '\n' | cut -c1-40)"
  if [ -z "$token" ]; then
    "$CA_FAIL" "dnsblockd CA parity - cannot derive the CA's DER identity (openssl x509 -outform DER failed): parity unproven"
    return 0
  fi

  # crl2pkcs7|pkcs7 is the only portable way to enumerate every certificate in
  # a bundle (openssl has no split command); the awk then writes one PEM per
  # file. ~296 certs cost roughly 5s of openssl calls — acceptable for a
  # post-deploy smoke, and fixtures stay in the millisecond range. This pass
  # answers one question only: does the bundle trust a DIFFERENT dnsblockd-CA
  # (a retired key left behind by a one-sided rotation)?
  tmp="$(mktemp -d)"
  mkdir -p "$tmp/certs"
  dir="$tmp/certs"
  all="$tmp/all.pem"
  openssl crl2pkcs7 -nocrl -certfile "$bundle" 2>/dev/null |
    openssl pkcs7 -print_certs 2>/dev/null >"$all" || true
  awk -v dir="$dir" 'BEGIN{n=0} /-----BEGIN (TRUSTED )?CERTIFICATE-----/{n++} {print > sprintf("%s/c%04d.pem", dir, n)}' "$all"

  matches=0
  foreign=""
  for entries in "$dir"/c*.pem; do
    [ -e "$entries" ] || continue
    meta="$(openssl x509 -in "$entries" -noout -subject -fingerprint -sha256 2>/dev/null || true)"
    case "$meta" in
    *dnsblockd-CA*) ;;
    *) continue ;;
    esac
    matches=$((matches + 1))
    fp="$(printf '%s\n' "$meta" | sed -n 's/^sha256 Fingerprint=//p')"
    if [ "$fp" != "$sops_fp" ]; then
      foreign="${foreign}${fp:-unparsed} "
    fi
  done
  rm -rf "$tmp"

  # Shape census: how many PLAIN and how many p11-kit TRUSTED blocks carry the
  # served CA's DER. One awk pass, no per-cert openssl calls.
  shape="$(awk -v tok="$token" '
    /-----BEGIN TRUSTED CERTIFICATE-----/ { kind = "trusted"; body = ""; next }
    /-----BEGIN CERTIFICATE-----/         { kind = "plain";   body = ""; next }
    /-----END (TRUSTED )?CERTIFICATE-----/ {
      if (kind != "" && index(body, tok)) { n[kind]++ }
      kind = ""; body = ""; next
    }
    kind != "" { body = body $0 }
    END { printf "%d %d\n", n["plain"] + 0, n["trusted"] + 0 }
  ' "$bundle")"
  plain="${shape% *}"
  trusted="${shape#* }"
  copies=$((plain + trusted))

  if [ -n "$foreign" ]; then
    "$CA_FAIL" "dnsblockd CA parity - a DIFFERENT dnsblockd-CA is trusted (${foreign% }) while the proxy serves ${sops_fp}: a retired key keeps trust, so a leaked old key still MITMs"
  elif [ "$copies" -eq 0 ] && [ "$matches" -gt 0 ]; then
    # The subject scan found the CA but no block carried its DER: the bundle's
    # shape defeated the classifier, so parity is UNPROVEN. Never read an
    # unmatched copy as "trusted" (a swallowed read is a failed read).
    "$CA_WARN" "dnsblockd CA parity - the CA is trusted but no block carries its DER body (${matches} subject match(es), classifier matched 0): parity unproven, inspect ${bundle} by hand"
  elif [ "$copies" -eq 0 ]; then
    "$CA_FAIL" "dnsblockd CA parity - no dnsblockd-CA in ${bundle}: the proxy serves a CA this host does not trust (a rotation touched one side only — sops vs security.pki.certificates)"
  elif ! openssl x509 -in "$sops_ca" -noout -checkend $((90 * 86400)) >/dev/null 2>&1; then
    "$CA_WARN" "dnsblockd CA parity - trust anchor == serving CA, but it expires within 90 days: rotate sops + security.pki.certificates TOGETHER (docs/services/dnsblockd.md 'CA rotation')"
  elif [ "$copies" -eq 1 ]; then
    "$CA_PASS" "dnsblockd CA parity - trust anchor == serving CA (${sops_fp:0:17}…, valid >90d, single entry)"
  elif [ "$plain" -eq 1 ] && [ "$trusted" -eq 1 ]; then
    "$CA_PASS" "dnsblockd CA parity - trust anchor == serving CA (${sops_fp:0:17}…, valid >90d): one plain + one p11-kit TRUSTED copy, the documented buildcatrust steady state (docs/services/dnsblockd.md 'duplicate-counter')"
  else
    "$CA_WARN" "dnsblockd CA parity - trusted and identical, but the bundle carries it ${plain} plain + ${trusted} TRUSTED (${copies} copies), NOT the documented 1 plain + 1 TRUSTED steady state: a REAL second writer exists; hunt it (docs/services/dnsblockd.md 'duplicate-counter')"
  fi
}
