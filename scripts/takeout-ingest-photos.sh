#!/usr/bin/env bash
# takeout-ingest-photos.sh — Google Photos Takeout -> Immich (Gate G3; plan:
# docs/planning/2026-11-11_09-30_google-takeout-retirement-pipeline.md; the
# 2026-12-19 rereview:
# docs/planning/2026-12-19_14-05_takeout-rereview-lartyhd-racedriver8k-metadata-first.md).
#
# Wraps immich-go 0.32.0 (`upload from-google-photos`). What it is fed is
# INGEST_SCOPE:
#   photos (default)  the EXTRACTED Google Photos product tree,
#                     extracted/Takeout (takeout-extract.sh --members
#                     'Takeout/Google Photos/*', run here when it is absent).
#                     A Takeout zip holds every product, and the whole-zip
#                     feed of 2026-11-15 put 238 Drive images into the photo
#                     library; the product tree holds photos, videos, sidecars
#                     and album lists only.
#   all               the whole declared zips, the feed before 2026-12-19:
#                     images of every product land in the library. Kept for a
#                     replay of that feed.
# Pinned flags and why:
#   --include-unmatched   REQUIRED for no-data-loss: modern Takeouts ship no
#                         JSON sidecar for unedited photos; without this flag
#                         immich-go would SKIP most of the library.
#   --sync-albums         recreate Google Photos albums as Immich albums
#   --include-archived/-partner  archived + partner-shared content is data too
#   --on-errors stop      (immich-go default) — a failing upload FAILS the run;
#                         never bulk-continue silently
# Stacking. Pairs and bursts arrive STACKED and complete; the three values
# are passed explicitly, so the result does not depend on immich-go's default
# (2026-11-15 live: 870 RAW+JPEG pairs arrived side by side, no stack):
#   INGEST_MANAGE_RAW_JPEG    NoStack | StackCoverRaw | StackCoverJPG   (default StackCoverJPG)
#   INGEST_MANAGE_HEIC_JPEG   NoStack | StackCoverHeic | StackCoverJPG  (default StackCoverJPG)
#   INGEST_MANAGE_BURST       NoStack | Stack                       (default Stack)
#   immich-go's Keep* values upload one format of a pair and skip the other;
#   this wrapper refuses them (a human decides deletions, never the importer).
# Env opt-ins: INGEST_TRASHED=1 adds --include-trashed (deleted-in-Google
#   content; default OFF to keep Immich clean — count them first via
#   logs/zip-entries.tsv if in doubt). INGEST_ON_ERRORS overrides the pinned
#   --on-errors stop (valid: stop|continue|accept N) — use `continue` ONLY to
#   complete a run whose sole failures are the designed 403s: the key scope
#   has NO asset.delete, so immich-go's quality-upgrade path (upload better +
#   DELETE the old server asset) is refused and both versions are kept — a
#   human decides deletions, never the importer (2026-11-15 live: 22 upgrade
#   conflicts left old+new side by side while 876 uploads waited behind stop).
# After a clean run the import is audited by content
#   (scripts/takeout-audit-immich.sh, Gate G3.5: every file of the Photos
#   product in an Immich asset, with the sidecar's time, place, description
#   and favorite). A FAIL fails this script with exit 1; INGEST_SKIP_AUDIT=1
#   skips the audit.
#
# Prereqs: Gate G2 green (scripts/takeout-verify.sh) and an Immich API key
# rendered by the `immich-api-key-provision` converger from
# services.immich.apiKeys.takeout-import (0400 env file, default
# /var/lib/immich-api-keys/takeout-import.env; override with
# TAKEOUT_IMMICH_ENV). No key ever lives in the staging directory: the
# converger owns minting, scope, and rotation. IMMICH_API_KEY in the
# environment wins over the file (ephemeral/override runs).
#
# Usage:
#   bash scripts/takeout-ingest-photos.sh <staging-dir> [--dry-run]
#   bash scripts/takeout-ingest-photos.sh --selftest
# Exit codes: 0 = uploaded and audited clean; 1 = the content audit FAILED;
#   2 = usage, key, feed or immich-go error (immich-go's own status is in
#   its last log lines).
set -euo pipefail

_here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
readonly HERE=$_here

die() {
  echo "takeout-ingest-photos: ERROR: $*" >&2
  exit 2
}
log() { echo "[$(date '+%F %T')] $*"; }

ZIPS=()

# the declared zips of a staging (logs/declared-zips.txt from Gate G2, else
# the legacy part-*.zip glob), relative to the staging root
collect_declared_zips() {
  local root=$1 name
  ZIPS=()
  if [ -s "$root/logs/declared-zips.txt" ]; then
    while IFS= read -r name; do
      [ -n "$name" ] || continue
      [ -f "$root/zips/$name" ] || die "declared part missing from zips/: $name (re-run scripts/takeout-verify.sh)"
      ZIPS+=("zips/$name")
    done <"$root/logs/declared-zips.txt"
  else
    for name in "$root"/zips/part-*.zip; do
      [ -f "$name" ] || continue
      ZIPS+=("zips/$(basename "$name")")
    done
  fi
  [ ${#ZIPS[@]} -gt 0 ] || die "no zips to feed immich-go (no logs/declared-zips.txt, no zips/part-*.zip) — run scripts/takeout-verify.sh first"
}

CHOICE=""
# a stacking option: the environment value or its default, and only a value
# that keeps every file of a pair. Sets CHOICE.
choice() {
  local name=$1 value allowed
  value=${!1:-$2}
  shift 2
  allowed=" $* "
  case $allowed in
  *" $value "*) ;;
  *)
    die "$name=$value is not one of:$allowed. immich-go also takes Keep* values there; those upload one format of a pair and skip the other, so this wrapper refuses them (a human decides deletions, never the importer)"
    ;;
  esac
  CHOICE=$value
}

main() {
  [ $# -ge 1 ] || die "usage: $0 <staging-dir> [--dry-run]"
  local root=$1 dry="" extra=()
  [ "${2:-}" = "--dry-run" ] && dry=1 && extra+=(--dry-run)

  [ -d "$root/zips" ] || [ -d "$root/extracted/Takeout/Google Photos" ] || die "no staging at $root (neither zips/ nor an extracted Photos tree)"
  [ -f "$root/photos-media-count.txt" ] || die "run scripts/takeout-verify.sh first (Gate G2) — photos-media-count.txt is the reconciliation base"

  # Immich key: converger-rendered env file (services.immich.apiKeys.takeout-import).
  # Scope lives in Nix, never here — this script only consumes the rendered file.
  local envfile=${TAKEOUT_IMMICH_ENV:-/var/lib/immich-api-keys/takeout-import.env}
  local apikey="" apiurl=""
  if [ -n "${IMMICH_API_KEY:-}" ]; then
    apikey=$IMMICH_API_KEY
    log "using IMMICH_API_KEY from the environment (converger env file not consulted)"
  elif [ -r "$envfile" ]; then
    [ "$(stat -c %a "$envfile")" = "400" ] ||
      die "$envfile must be 0400 (secret-at-rest rule) — it is $(stat -c %a "$envfile"); re-run: sudo systemctl restart immich-api-key-provision"
    apikey=$(sed -n 's/^IMMICH_API_KEY=//p' "$envfile")
    apiurl=$(sed -n 's/^IMMICH_URL=//p' "$envfile")
    [ -n "$apikey" ] || die "$envfile has no IMMICH_API_KEY line — re-render: sudo systemctl restart immich-api-key-provision"
    log "using converger key from $envfile"
  else
    die "no Immich API key: $envfile absent and IMMICH_API_KEY unset.
  The key is machine-minted (Immich is OIDC-only) by the root converger:
    sudo systemctl start immich-api-key-provision
  Declared scope: services.immich.apiKeys.takeout-import (platforms/nixos/system/configuration.nix).
  Rotation: rm $envfile && sudo systemctl restart immich-api-key-provision"
  fi

  # URL: the converger bakes IMMICH_URL into env-format keys. Manifest port
  # lookup is only a fallback (plain-format keys), never a hardcoded literal
  # (script-port-audit).
  if [ -z "$apiurl" ]; then
    local manifest="${SYSTEMNIX_MANIFEST:-/etc/systemnix/integration-manifest.json}"
    [ -f "$manifest" ] || die "integration manifest missing at $manifest — run on evo-x2 (deployed host)"
    local port
    port=$(jq -r '.ports["immich"] // empty' <"$manifest")
    [ -n "$port" ] || die "immich port not found in manifest — is immich enabled?"
    apiurl="http://localhost:$port"
  fi

  local immich_go_bin=""
  if command -v immich-go >/dev/null 2>&1; then
    immich_go_bin=immich-go
  else
    log "immich-go not on PATH — falling back to nix shell nixpkgs#immich-go (the registry's nixpkgs, so its version can move; on evo-x2 the system package list carries the locked 0.32.0 since 2026-12-28)"
    immich_go_bin="nix shell nixpkgs#immich-go -c immich-go"
  fi

  mkdir -p "$root/logs"
  chmod 700 "$root/logs"

  # What immich-go reads (INGEST_SCOPE, header).
  local scope=${INGEST_SCOPE:-photos} feed=()
  local photos_dir="$root/extracted/Takeout"
  case $scope in
  photos)
    if [ ! -d "$photos_dir/Google Photos" ]; then
      # the product is extracted from the declared zips; the extract script
      # has its own capacity gate and reconciles its result
      collect_declared_zips "$root"
      local extract=(bash "$HERE/takeout-extract.sh" "$root" --members 'Takeout/Google Photos/*')
      if [ -n "$dry" ]; then
        log "dry-run: no Photos extract under $root/extracted; a real run would first execute: ${extract[*]}"
        log "dry-run: it would then feed immich-go $photos_dir; nothing was uploaded"
        exit 0
      fi
      log "extracting the Google Photos product from ${#ZIPS[@]} declared zip(s) into $photos_dir"
      "${extract[@]}" || die "takeout-extract.sh failed — read its lines above; nothing was uploaded"
    fi
    [ -d "$photos_dir/Google Photos" ] || die "no extracted/Takeout/Google Photos after the extract run — nothing was uploaded"
    feed=("$photos_dir")
    log "scope photos: feeding immich-go the extracted product tree $photos_dir"
    ;;
  all)
    collect_declared_zips "$root"
    feed=("${ZIPS[@]}")
    log "scope all: feeding immich-go ${#ZIPS[@]} declared zip(s) (name-tolerant list; images of every Takeout product land in the library)"
    ;;
  *)
    die "INGEST_SCOPE=$scope is not one of: photos all"
    ;;
  esac

  local raw_jpeg heic_jpeg burst
  choice INGEST_MANAGE_RAW_JPEG StackCoverJPG NoStack StackCoverRaw StackCoverJPG
  raw_jpeg=$CHOICE
  choice INGEST_MANAGE_HEIC_JPEG StackCoverJPG NoStack StackCoverHeic StackCoverJPG
  heic_jpeg=$CHOICE
  choice INGEST_MANAGE_BURST Stack NoStack Stack
  burst=$CHOICE
  log "stacking: raw+jpeg $raw_jpeg, heic+jpeg $heic_jpeg, burst $burst (every file kept)"

  log "expected media (from Gate G2 inventory):"
  cat "$root/photos-media-count.txt"
  [ "${INGEST_TRASHED:-0}" = "1" ] && extra+=(--include-trashed)

  log "starting immich-go (dry-run: ${dry:-no}) — log: logs/immich-go.log"
  local rc=0
  (
    cd "$root"
    # shellcheck disable=SC2086 # immich_go_bin is a deliberately word-split command prefix
    # Connection flags attach to the `upload` subcommand, in DOUBLE-DASH
    # form (immich-go 0.32.0 has NO root -server/-api-key, and pflag parses
    # single-dash long names as shorthand clusters: `-api-key` died as
    # `unknown shorthand flag: 'a'` — caught by the 2026-11-15 dry-runs).
    $immich_go_bin \
      upload \
      --server "$apiurl" \
      --api-key "$apikey" \
      --no-ui \
      --client-timeout 30m \
      --log-file logs/immich-go.log \
      --log-level INFO \
      from-google-photos \
      --include-unmatched \
      --include-archived \
      --include-partner \
      --sync-albums \
      --people-tag \
      --takeout-tag \
      --manage-raw-jpeg="$raw_jpeg" \
      --manage-heic-jpeg="$heic_jpeg" \
      --manage-burst="$burst" \
      --on-errors "${INGEST_ON_ERRORS:-stop}" \
      "${extra[@]}" \
      "${feed[@]}"
  ) || rc=$?

  if [ "$rc" -ne 0 ]; then
    die "immich-go exited $rc — last 30 log lines follow; reconcile counts before ANY retry (duplicates are safe: checksum dedup)\n$(tail -30 "$root/logs/immich-go.log" 2>/dev/null)"
  fi
  if [ -n "$dry" ]; then
    log "immich-go dry-run finished clean — a real run uploads, then the content audit follows"
    exit 0
  fi

  # Gate G3.5: the upload counts for nothing until every file is in Immich
  # with its sidecar metadata
  if [ "${INGEST_SKIP_AUDIT:-0}" = "1" ]; then
    log "INGEST_SKIP_AUDIT=1: the content audit (takeout-audit-immich.sh) was NOT run — the import is not verified"
    exit 0
  fi
  log "auditing the import by content (takeout-audit-immich.sh)"
  local audit_rc=0
  bash "$HERE/takeout-audit-immich.sh" "$root" || audit_rc=$?
  case $audit_rc in
  0) log "content audit PASS — the import is verified file by file" ;;
  2) die "the content audit could not run (rc 2: no key, or Immich did not answer) — the upload is NOT verified" ;;
  *)
    echo "takeout-ingest-photos: ERROR: the content audit FAILED — read the FAIL lines above; the import is NOT verified and must not be counted as done" >&2
    exit 1
    ;;
  esac
  log "immich-go finished clean and audited — check albums in the Immich UI (Gate G3)"
}

# --- selftest (hermetic: a stub immich-go, a stub audit and a stub extract;
# fixtures under XDG_CACHE_HOME; no network, no pool) ---
selftest() {
  local fx=${XDG_CACHE_HOME:-$HOME/.cache}/takeout-ingest-photos-selftest rc=0 r port=2283
  rm -rf "$fx"
  local bin=$fx/bin st=$fx/stage st2=$fx/stage2
  mkdir -p "$bin" "$st/zips" "$st/logs" "$st/extracted/Takeout/Google Photos/Photos from 2020" "$st2/zips" "$st2/logs"
  # the integration manifest the env-key runs fall back to for the URL
  printf '{"ports":{"immich":%s}}' "$port" >"$fx/manifest.json"
  cp "$(readlink -f "${BASH_SOURCE[0]}")" "$bin/takeout-ingest-photos.sh"
  printf 'zip-one' >"$st/zips/takeout-20261111000000-001.zip"
  printf 'zip-two' >"$st/zips/takeout-20261111000000-002.zip"
  printf '%s\n' takeout-20261111000000-001.zip takeout-20261111000000-002.zip >"$st/logs/declared-zips.txt"
  printf 'google_photos_media_files 1\n' >"$st/photos-media-count.txt"
  printf 'photo-a' >"$st/extracted/Takeout/Google Photos/Photos from 2020/a.jpg"
  cp "$st/zips/takeout-20261111000000-001.zip" "$st2/zips/"
  printf '%s\n' takeout-20261111000000-001.zip >"$st2/logs/declared-zips.txt"
  printf 'google_photos_media_files 1\n' >"$st2/photos-media-count.txt"

  # stubs: each records its arguments one per line
  cat >"$bin/immich-go" <<'STUB'
#!@BASH@
printf '%s\n' "$@" >"@FX@/immich-go.argv"
STUB
  cat >"$bin/takeout-audit-immich.sh" <<'STUB'
#!@BASH@
printf '%s\n' "$@" >"@FX@/audit.argv"
case "$(cat "@FX@/audit.mode" 2>/dev/null)" in
  fail) echo "VERDICT FAIL"; exit 1 ;;
  down) echo "Immich did not answer"; exit 2 ;;
  *) echo "VERDICT PASS"; exit 0 ;;
esac
STUB
  cat >"$bin/takeout-extract.sh" <<'STUB'
#!@BASH@
printf '%s\n' "$@" >"@FX@/extract.argv"
mkdir -p "$1/extracted/Takeout/Google Photos/Photos from 2020"
printf 'photo-a' >"$1/extracted/Takeout/Google Photos/Photos from 2020/a.jpg"
STUB
  sed -i -e "s|@FX@|$fx|g" -e "s|@BASH@|$BASH|g" "$bin/immich-go" "$bin/takeout-audit-immich.sh" "$bin/takeout-extract.sh"
  chmod +x "$bin/immich-go" "$bin/takeout-audit-immich.sh" "$bin/takeout-extract.sh"
  : >"$fx/audit.mode"

  check() {
    local name=$1 want=$2 got=$3
    if [ "$want" = "$got" ]; then echo "leg $name: OK"; else
      echo "leg $name: FAIL (want '$want', got '$got')"
      rc=1
    fi
  }
  hasf() { # hasf <file> <name> <fixed string>... : every string is in the file
    local file=$1 name=$2 s
    shift 2
    for s in "$@"; do
      if ! grep -qF -- "$s" "$file"; then
        echo "leg $name: FAIL ($file lacks: $s)"
        rc=1
        return
      fi
    done
    echo "leg $name: OK"
  }
  has() { hasf "$fx/out" "$@"; } # strings of the last run's output
  run() {
    # runs the wrapper against the stubs; RUN status is r. NO_ENV_KEY=1 leaves
    # IMMICH_API_KEY unset, so the converger env file (TAKEOUT_IMMICH_ENV) is read.
    r=0
    local keyenv=(IMMICH_API_KEY=k-test)
    [ "${NO_ENV_KEY:-0}" = "1" ] && keyenv=()
    PATH="$bin:$PATH" SYSTEMNIX_MANIFEST=$fx/manifest.json TAKEOUT_IMMICH_ENV=${TAKEOUT_IMMICH_ENV:-$fx/absent.env} \
      env "${keyenv[@]}" bash "$bin/takeout-ingest-photos.sh" "$@" >"$fx/out" 2>&1 || r=$?
  }
  arg_after() { awk -v f="$1" '$0 == f { getline; print; exit }' "$fx/immich-go.argv"; }
  arg_after_in() { awk -v f="$2" '$0 == f { getline; print; exit }' "$1"; }
  last_arg() { awk 'END { print }' "$fx/immich-go.argv"; }
  second_to_last_arg() { awk '{ a = b; b = $0 } END { print a }' "$fx/immich-go.argv"; }

  run "$st"
  check photos-scope-feeds-the-extracted-product-tree 0 "$r"
  check photos-scope-feed-path "$st/extracted/Takeout" "$(last_arg)"
  hasf "$fx/immich-go.argv" stacking-values-explicit "--manage-raw-jpeg=StackCoverJPG" "--manage-heic-jpeg=StackCoverJPG" "--manage-burst=Stack"
  has stacking-values-logged "stacking: raw+jpeg StackCoverJPG, heic+jpeg StackCoverJPG, burst Stack (every file kept)"
  check upload-first-argument upload "$(head -n1 "$fx/immich-go.argv")"
  check every-long-flag-is-double-dashed 0 "$(grep -c '^-[A-Za-z][A-Za-z-]*$' "$fx/immich-go.argv" || true)"
  check connection-flags-precede-the-subcommand "--server" "$(sed -n '2p' "$fx/immich-go.argv")"
  has env-key-falls-back-to-the-manifest-port "using IMMICH_API_KEY from the environment"

  INGEST_MANAGE_RAW_JPEG=StackCoverRaw INGEST_MANAGE_HEIC_JPEG=StackCoverHeic run "$st"
  check stacking-env-override 0 "$r"
  hasf "$fx/immich-go.argv" stacking-env-override-flags "--manage-raw-jpeg=StackCoverRaw" "--manage-heic-jpeg=StackCoverHeic" "--manage-burst=Stack"

  rm -f "$fx/immich-go.argv"
  INGEST_MANAGE_RAW_JPEG=KeepRaw run "$st"
  check stacking-dropping-value-refused 2 "$r"
  has stacking-dropping-value-explained "refuses them"
  check dropping-value-never-uploads absent "$([ -e "$fx/immich-go.argv" ] && echo present || echo absent)"
  INGEST_MANAGE_BURST=Maybe run "$st"
  check stacking-garbage-value-refused 2 "$r"
  INGEST_SCOPE=drive run "$st"
  check scope-garbage-refused 2 "$r"

  INGEST_SCOPE=all run "$st"
  check scope-all-feeds-the-declared-zips 0 "$r"
  check scope-all-first-zip "zips/takeout-20261111000000-001.zip" "$(second_to_last_arg)"
  check scope-all-last-zip "zips/takeout-20261111000000-002.zip" "$(last_arg)"

  # a staging without an extract: the extract runs first, then the tree is fed
  run "$st2"
  check missing-extract-runs-the-extract-first 0 "$r"
  check extract-members-argument "Takeout/Google Photos/*" "$(arg_after_in "$fx/extract.argv" --members)"
  check extract-receives-the-staging "$st2" "$(head -n1 "$fx/extract.argv")"
  check extract-then-feed "$st2/extracted/Takeout" "$(last_arg)"
  has clean-run-is-audited "auditing the import by content" "content audit PASS"
  check audit-receives-the-staging "$st2" "$(head -n1 "$fx/audit.argv")"

  # dry-run with no extract prints the plan and uploads nothing
  rm -rf "$st2/extracted" "$fx/immich-go.argv" "$fx/extract.argv"
  run "$st2" --dry-run
  check dry-run-without-extract-prints-the-plan 0 "$r"
  has dry-run-names-the-extract-command "would first execute: bash $bin/takeout-extract.sh $st2 --members Takeout/Google Photos/*" "nothing was uploaded"
  check dry-run-uploads-nothing absent "$([ -e "$fx/immich-go.argv" ] && echo present || echo absent)"
  run "$st" --dry-run
  has dry-run-is-forwarded "dry-run finished clean"
  hasf "$fx/immich-go.argv" dry-run-flag-reaches-immich-go "--dry-run"

  printf 'fail' >"$fx/audit.mode"
  run "$st"
  check audit-fail-fails-the-run 1 "$r"
  has audit-fail-is-worded "the import is NOT verified"
  printf 'down' >"$fx/audit.mode"
  run "$st"
  check audit-unreachable-is-no-verdict 2 "$r"
  has audit-unreachable-is-worded "could not run"
  : >"$fx/audit.mode"
  INGEST_SKIP_AUDIT=1 run "$st"
  check skip-audit-is-stated 0 "$r"
  has skip-audit-is-worded "was NOT run" "not verified"

  # key contract
  NO_ENV_KEY=1 run "$st"
  check missing-key-dies 2 "$r"
  has missing-key-names-the-converger-and-rotation "immich-api-key-provision" "Rotation:"
  run "$st"
  check env-key-falls-back-to-the-manifest-port 0 "$r"
  check manifest-port-url "http://localhost:$port" "$(arg_after --server)"
  check env-key-on-the-command "k-test" "$(arg_after --api-key)"

  printf 'IMMICH_API_KEY=k-file\nIMMICH_URL=http://immich.test\n' >"$fx/keys.env"
  chmod 644 "$fx/keys.env"
  NO_ENV_KEY=1 TAKEOUT_IMMICH_ENV=$fx/keys.env run "$st"
  check key-file-0644-rejected 2 "$r"
  has key-file-0644-explained "must be 0400"
  chmod 400 "$fx/keys.env"
  NO_ENV_KEY=1 TAKEOUT_IMMICH_ENV=$fx/keys.env run "$st"
  check key-file-0400-accepted 0 "$r"
  check key-file-url-used "http://immich.test" "$(arg_after --server)"
  check key-file-key-used "k-file" "$(arg_after --api-key)"
  # the environment key wins, and a file it makes unreadable-by-rule is never consulted
  chmod 644 "$fx/keys.env"
  TAKEOUT_IMMICH_ENV=$fx/keys.env run "$st"
  check env-key-wins-and-the-file-is-not-read 0 "$r"
  check env-key-value "k-test" "$(arg_after --api-key)"

  # zip list contract
  printf '%s\n' takeout-20261111000000-001.zip takeout-20261111000000-009.zip >"$st/logs/declared-zips.txt"
  INGEST_SCOPE=all run "$st"
  check declared-part-missing-dies 2 "$r"
  has declared-part-missing-named "declared part missing from zips/: takeout-20261111000000-009.zip"
  printf '%s\n' takeout-20261111000000-001.zip takeout-20261111000000-002.zip >"$st/logs/declared-zips.txt"
  local st3=$fx/stage3
  mkdir -p "$st3/zips" "$st3/logs"
  printf 'zip' >"$st3/zips/part-01.zip"
  printf 'google_photos_media_files 1\n' >"$st3/photos-media-count.txt"
  INGEST_SCOPE=all run "$st3"
  check legacy-part-glob-fallback 0 "$r"
  check legacy-part-fed "zips/part-01.zip" "$(last_arg)"
  local st4=$fx/stage4
  mkdir -p "$st4/zips"
  printf 'google_photos_media_files 1\n' >"$st4/photos-media-count.txt"
  INGEST_SCOPE=all run "$st4"
  check empty-staging-dies 2 "$r"
  has empty-staging-explained "no zips to feed"

  [ "$rc" -eq 0 ] && echo "PASS: takeout-ingest-photos selftest" || echo "FAIL: takeout-ingest-photos selftest"
  exit "$rc"
}

if [ "${1:-}" = "--selftest" ]; then
  selftest
else
  main "$@"
fi
