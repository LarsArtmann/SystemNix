#!/usr/bin/env bash
# takeout-audit-immich.sh — Gate G3.5 of the Google Takeout pipeline: a
# read-only audit of an Immich import BY CONTENT (plan:
# docs/planning/2026-12-19_14-05_takeout-rereview-lartyhd-racedriver8k-metadata-first.md §5.3).
#
# Gate G3 counts uploads. This gate answers the question the owner asks of an
# import — is it all there, with the right metadata? — by joining every file
# of the Google Photos product that is not a JSON sidecar (media, including a
# component Takeout shipped without an extension) to an Immich asset through
# the SHA-1 content checksum Immich stores for each asset, then comparing the
# Takeout sidecar with what Immich shows:
#   taken time   photoTakenTime.timestamp   <-> exifInfo.dateTimeOriginal
#                                          (fileCreatedAt when there is no EXIF date)
#   GPS          geoDataExif, else geoData  <-> exifInfo.latitude / longitude
#   description  description                <-> asset description
#   favorite     favorited                  <-> isFavorite
# A media file whose content is in no Immich asset is a FAIL. A sidecar value
# that disagrees is a FAIL. Zero media is never a pass. Nothing is written to
# Immich; the only key needed is a read-only one.
#
# Sources (the zips stay ground truth; --source picks):
#   auto       an extracted Photos tree when the staging has one
#              (extracted/Takeout/Google Photos or extracted/Google Photos),
#              else the zips, streamed member by member (slower: no extract)
#   extracted  the tree only
#   zips       the zips only
# The archive listing needs a key Immich answers for it; a 401/403 there is a
# WARN, not an error, and a media file that sits in the Immich archive then
# reads as missing (the report says so).
#
# Prereqs: Gate G2 green (scripts/takeout-verify.sh) and an Immich API key
# rendered by the `immich-api-key-provision` converger from
# services.immich.apiKeys.takeout-import (0400 env file, default
# /var/lib/immich-api-keys/takeout-import.env; override with
# TAKEOUT_IMMICH_ENV). IMMICH_API_KEY and IMMICH_URL in the environment win.
# The key travels in a 0600 header file (`curl -H @file`), never in argv.
#
# Usage:
#   bash scripts/takeout-audit-immich.sh <staging-dir> [--source auto|extracted|zips]
#          [--time-tol SECONDS] [--gps-tol DEGREES] [--report FILE] [--no-report]
#   bash scripts/takeout-audit-immich.sh --selftest
#
# Report: <staging>/logs/audit-immich-<timestamp>.txt unless --report names a
# file or --no-report is given. It holds media paths and counts, no secret.
#
# Exit codes: 0 = every media file is in Immich by content and every sidecar
# value agrees; 1 = a mismatch or a missing file (the report names them);
# 2 = usage error, no key, or Immich not answering (no verdict).
set -euo pipefail

die() {
  echo "takeout-audit-immich: ERROR: $*" >&2
  exit 2
}
log() { echo "[$(date '+%F %T')] $*"; }
usage() {
  awk '/^set -euo pipefail/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"
  exit 0
}

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MEDIA_RE='\.(jpeg|jpg|png|gif|webp|heic|heif|avif|jxl|dng|cr2|cr3|nef|nrw|arw|rw2|orf|pef|sr2|raf|tif|tiff|mp4|mov|m4v|mpg|mkv|mod|mmv|avi|divx|tod|wmv|asf|3gp|3g2|m2t|m2ts|mts|insp|insv)$'
PAGE_SIZE=1000
MAX_FAIL=25
APIKEY="" APIURL="" HTTP_CODE="" ARCHIVE_DENIED=0 HDRFILE=""

# sidecar JSON (or an unreadable one) -> sec, lat, lon, desc, favorited, archived, path
# shellcheck disable=SC2016 # a jq program, expanded by jq
SIDECAR_JQ='def n: if . == null then 0 else (try tonumber catch 0) end;
  (try (.photoTakenTime.timestamp | n) catch 0) as $sec
  | (try (.geoDataExif.latitude | n) catch 0) as $elat | (try (.geoDataExif.longitude | n) catch 0) as $elon
  | (try (.geoData.latitude | n) catch 0) as $glat | (try (.geoData.longitude | n) catch 0) as $glon
  | (if ($elat != 0 or $elon != 0) then [$elat, $elon] else [$glat, $glon] end) as $g
  | [ $sec, $g[0], $g[1], ((.description // "") | tostring), ((.favorited // false) | tostring), ((.archived // false) | tostring), $p ]
  | @tsv'

ASSETS_JQ='def items: if (.assets | type) == "object" then (.assets.items // []) else (.assets // []) end;
  items[] | [ (.checksum // ""), (.id // ""), (.fileCreatedAt // ""), (((.exifInfo // {}).dateTimeOriginal // "")),
              (((.exifInfo // {}).latitude // "") | tostring), (((.exifInfo // {}).longitude // "") | tostring),
              ((.description // "") | tostring), ((.isFavorite // false) | tostring), ((.isArchived // false) | tostring) ]
  | @tsv'

# --- date arithmetic (days_from_civil: Howard Hinnant's algorithm) and the
# base64 checksum decode, in awk: one process for the whole join.
AWK_FUNCS='
function days_from_civil(y, m, d,    era, yoe, doy, doe, mp) {
  # days since 1970-01-01 (Howard Hinnant, chrono Compatible Low-Level Date Algorithms)
  y -= (m <= 2)
  era = int((y >= 0 ? y : y - 399) / 400)
  yoe = y - era * 400
  mp = (m > 2 ? m - 3 : m + 9)
  doy = int((153 * mp + 2) / 5) + d - 1
  doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
  return era * 146097 + doe - 719468
}
# ISO 8601 (T or space separator, fraction, Z or +-HH:MM offset) -> epoch seconds.
function iso_epoch(s,    y, mo, d, h, mi, se, rest, off, i, j, p, sign, o) {
  if (length(s) < 19) return ""
  if (substr(s, 5, 1) != "-" || substr(s, 8, 1) != "-") return ""
  if (substr(s, 11, 1) != "T" && substr(s, 11, 1) != " ") return ""
  y = substr(s, 1, 4) + 0; mo = substr(s, 6, 2) + 0; d = substr(s, 9, 2) + 0
  h = substr(s, 12, 2) + 0; mi = substr(s, 15, 2) + 0; se = substr(s, 18, 2) + 0
  if (y < 1600 || mo < 1 || mo > 12 || d < 1 || d > 31 || h > 23 || mi > 59 || se > 60) return ""
  rest = substr(s, 20)
  off = 0
  i = index(rest, "+"); j = index(rest, "-")
  if (i > 0 || j > 0) {
    if (i == 0) i = 999999
    if (j == 0) j = 999999
    if (j < i) { p = j; sign = -1 } else { p = i; sign = 1 }
    o = substr(rest, p + 1, 6)
    gsub(/[^0-9]/, "", o)
    off = sign * (substr(o, 1, 2) + 0) * 3600
    if (length(o) >= 4) off += sign * (substr(o, 3, 2) + 0) * 60
  }
  return days_from_civil(y, mo, d) * 86400 + h * 3600 + mi * 60 + se - off
}
# Immich stores the SHA-1 of an asset base64-encoded; take it to lowercase hex.
function checksum_hex(s,    out, i, g, k, c, v, n, hx) {
  if (length(s) == 40 && s ~ /^[0-9a-fA-F]+$/) return tolower(s)
  out = ""
  sub(/=+$/, "", s)
  for (i = 1; i <= length(s); i += 4) {
    g = substr(s, i, 4); n = 0
    for (k = 0; k < 4; k++) {
      c = substr(g, k + 1, 1)
      v = (c == "") ? 0 : index(B64, c) - 1
      if (v < 0) return ""
      n = n * 64 + v
    }
    hx = sprintf("%06x", n)
    out = out substr(hx, 1, int(length(g) * 6 / 8) * 2)
  }
  return (length(out) == 40) ? out : ""
}
'
B64='ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'

# container<TAB>path lines -> media files and the sidecar of each (same
# directory, name = media name + "." ... + ".json"; a supplemental-metadata
# sidecar wins, then the shortest name).
# shellcheck disable=SC2016 # an awk program, expanded by awk
CLASSIFY_AWK='
  { if (only != "" && index($2, only) != 1) { skipped++; next }
    if ($2 ~ /\/$/) next  # a directory entry of a zip listing
    p = $2; n = split(p, parts, "/"); f = parts[n]; dir = substr(p, 1, length(p) - length(f) - 1)
    if (f ~ /\.json$/) {
      # a sidecar is named after ONE media: <media>.supplemental-metadata.json
      # (first choice), <media>.json, or <media>(n).json (last). Anything
      # else after the media name, the .jpg of a sibling for instance, makes
      # the file the sidecar of that sibling, never of the shorter name.
      s = f; sub(/\.json$/, "", s)
      rank = 1
      if (s ~ /\([0-9]+\)$/) { rank = 2; sub(/\([0-9]+\)$/, "", s) }
      if (s ~ /\.supplemental-metadata$/) { rank -= 2; sub(/\.supplemental-metadata$/, "", s) }
      print dir "/" s "\t" rank "\t" length(f) "\t" $0 > side; side_count++; next
    }
    # everything else in the product is media, a component Takeout shipped
    # without an extension included (a motion photo video named *.MP)
    print $0 > media; media_count++
    if (tolower(f) !~ re) unusual++ }
  END { printf "LIST media=%d sidecars=%d unusual_names=%d\n", media_count, side_count, unusual > "/dev/stderr" }'

load_api() {
  local envfile=${TAKEOUT_IMMICH_ENV:-/var/lib/immich-api-keys/takeout-import.env}
  APIURL=${IMMICH_URL:-}
  if [ -n "${IMMICH_API_KEY:-}" ]; then
    APIKEY=$IMMICH_API_KEY
    log "using IMMICH_API_KEY from the environment (converger env file not consulted)"
  elif [ -r "$envfile" ]; then
    [ "$(stat -c %a "$envfile")" = "400" ] ||
      die "$envfile must be 0400 (secret-at-rest rule) — it is $(stat -c %a "$envfile"); re-run: sudo systemctl restart immich-api-key-provision"
    APIKEY=$(sed -n 's/^IMMICH_API_KEY=//p' "$envfile")
    [ -n "$APIKEY" ] || die "$envfile has no IMMICH_API_KEY line — re-render: sudo systemctl restart immich-api-key-provision"
    [ -n "$APIURL" ] || APIURL=$(sed -n 's/^IMMICH_URL=//p' "$envfile")
    log "using converger key from $envfile"
  else
    die "no Immich API key: $envfile absent and IMMICH_API_KEY unset.
  The key is machine-minted (Immich is OIDC-only) by the root converger:
    sudo systemctl start immich-api-key-provision"
  fi
  if [ -z "$APIURL" ]; then
    # Manifest port lookup only, never a hardcoded literal (script-port-audit).
    local manifest="${SYSTEMNIX_MANIFEST:-/etc/systemnix/integration-manifest.json}" port
    [ -f "$manifest" ] || die "no IMMICH_URL and integration manifest missing at $manifest — run on evo-x2, or export IMMICH_URL"
    port=$(jq -r '.ports["immich"] // empty' <"$manifest")
    [ -n "$port" ] || die "immich port not found in manifest — is immich enabled?"
    APIURL="http://localhost:$port"
  fi
  APIURL=${APIURL%/}
}

# One page of a search: $1 visibility word. Prints the response body and its
# HTTP status as the last line; the caller splits them (a command
# substitution is a subshell, so the status cannot travel in a variable).
http_post() {
  local body=$1
  curl -sS --max-time 120 -X POST "$APIURL/api/search/metadata" -H @"$HDRFILE" \
    -H 'Content-Type: application/json' -H 'Accept: application/json' \
    -d "$body" -w '\n%{http_code}'
}

# media.tsv: sha1, sec, lat, lon, desc, favorited, archived, path (one row per
# DISTINCT content; a copy in another album folder is the same media).
index_extracted() {
  local work=$1
  find "$PHOTOS" -type f -printf '\t%p\n' >"$work/all.tsv"
  classify "$work"
  local path h sidefile
  cut -f2- "$work/media.loc" >"$work/paths"
  xargs -d '\n' -a "$work/paths" -r -n 200 sha1sum >"$work/hashes.raw" 2>"$work/sha1.err" ||
    die "sha1sum failed: $(head -3 "$work/sha1.err")"
  awk '{ i = index($0, "\t"); print substr($0, i + 1) "\t" substr($0, 1, i - 1) }' \
    <(sed 's/^\([0-9a-f]\{40\}\)  /\1\t/' "$work/hashes.raw") >"$work/hashed.tsv"
  while IFS=$'	' read -r path h; do
    sidefile=${SIDE[$(side_key "$path")]:-}
    if [ -n "$sidefile" ]; then half=$(sidecar_half "$path" <"$sidefile"); else half=$(no_sidecar_half "$path"); fi
    printf '%s\t%s\n' "$h" "$half"
  done <"$work/hashed.tsv" | LC_ALL=C sort -t$'\t' -k1,1 -u >"$work/media.tsv"
}

index_zips() {
  local root=$1 work=$2 zip name
  : >"$work/all.tsv"
  if [ -s "$root/logs/declared-zips.txt" ]; then
    while IFS= read -r name; do
      [ -n "$name" ] && [ -f "$root/zips/$name" ] || continue
      list_zip "$root/zips/$name" "$work"
    done <"$root/logs/declared-zips.txt"
  else
    for zip in "$root"/zips/*.zip; do
      [ -f "$zip" ] || continue
      list_zip "$zip" "$work"
    done
  fi
  [ -s "$work/all.tsv" ] || die "no zips with Takeout members under $root/zips"
  classify "$work" "Takeout/Google Photos/"
  local zip path h side esc half
  while IFS=$'\t' read -r zip path; do
    h=$(unzip -p "$zip" "$(unzip_escape "$path")" | sha1sum | cut -d' ' -f1) ||
      die "cannot read member $path from $zip (corrupt zip? run takeout-verify.sh)"
    side=${SIDE[$(side_key "$path")]:-}
    if [ -n "$side" ]; then
      esc=$(unzip_escape "${side#*$'\t'}")
      half=$(unzip -p "$zip" "$esc" | sidecar_half "$path")
    else
      half=$(no_sidecar_half "$path")
    fi
    printf '%s\t%s\n' "$h" "$half"
  done <"$work/media.loc" | LC_ALL=C sort -t$'\t' -k1,1 -u >"$work/media.tsv"
}

list_zip() {
  local zip=$1 work=$2
  unzip -Z1 "$zip" | awk -v z="$zip" '{ print z "\t" $0 }' >>"$work/all.tsv" ||
    die "cannot list $zip (corrupt zip? run takeout-verify.sh first)"
}

# Reads $work/all.tsv (container<TAB>path). Writes media.loc (container<TAB>path
# of every media file) and fills SIDE[key] = container<TAB>path of the sidecar.
classify() {
  # $1 work dir, $2 optional path prefix (a zip holds every product; only
  # members under the prefix are the Google Photos product)
  local work=$1 only=${2-} key rest
  : >"$work/media.loc"
  : >"$work/sides"
  awk -F '\t' -v re="${MEDIA_RE//\\/\\\\}" -v only="$only" -v media="$work/media.loc" -v side="$work/sides" \
    "$CLASSIFY_AWK" "$work/all.tsv" || die "classification failed"
  [ -s "$work/media.loc" ] || die "no media files under the Google Photos product (zero media is never a pass)"
  SIDE=()
  while IFS=$'\t' read -r key _ _ rest; do
    [ -n "${SIDE[$key]:-}" ] || SIDE[$key]=$rest
  done < <(LC_ALL=C sort -t$'\t' -k1,1 -k2,2n -k3,3n "$work/sides")
}

side_key() {
  local p=$1
  printf '%s/%s' "${p%/*}" "${p##*/}"
}

no_sidecar_half() {
  printf '0\t0\t0\t\tfalse\tfalse\t%s' "$1"
}

# stdin: one sidecar JSON (anything else reads as no sidecar). Prints the six
# sidecar fields and the media path, tab separated.
sidecar_half() {
  local path=$1 row
  row=$(jq -Rs -r --arg p "$path" "(try fromjson catch {}) | $SIDECAR_JQ" 2>/dev/null) || row=""
  if [ -n "$row" ] && [ "$(awk -F'\t' '{ print NF }' <<<"$row")" = 7 ]; then
    printf '%s' "$row"
  else
    no_sidecar_half "$path"
  fi
}

# unzip treats member patterns as globs; a name with [ * ? is escaped.
unzip_escape() {
  local m=$1
  m=${m//\\/\\\\}
  m=${m//\[/\\[}
  m=${m//\*/\\*}
  m=${m//\?/\\?}
  printf '%s' "$m"
}

# Appends TSV rows (stored checksum first) to assets.raw.
fetch_assets() {
  local vis=$1 work=$2 page=1 body resp code n next
  while :; do
    body="{\"page\":$page,\"size\":$PAGE_SIZE,\"withExif\":true,\"isOwner\":true,\"withDeleted\":false}"
    [ "$vis" = archive ] && body=$(jq -c '. + {visibility: "archive"}' <<<"$body")
    code=0
    resp=$(http_post "$body") || code=$?
    HTTP_CODE=${resp##*$'\n'}
    resp=${resp%$'\n'*}
    if [ "$code" -ne 0 ]; then
      die "Immich did not answer (curl rc $code, http ${HTTP_CODE:-none}) at $APIURL — no verdict"
    fi
    if [ "$HTTP_CODE" = 401 ] || [ "$HTTP_CODE" = 403 ]; then
      if [ "$vis" = archive ]; then
        ARCHIVE_DENIED=1
        log "WARN: this key cannot list the archive (http $HTTP_CODE): archived media cannot be verified here"
        return 0
      fi
      die "Immich refused the search (http $HTTP_CODE): ${resp:0:200} — the key needs asset.read"
    fi
    [ "$HTTP_CODE" = 200 ] || die "Immich search answered http $HTTP_CODE: ${resp:0:200}"
    n=$(jq -r 'if (.assets | type) == "object" then (.assets.items // [] | length) else (.assets // [] | length) end' <<<"$resp") ||
      die "Immich answered something that is not a search result: ${resp:0:200}"
    jq -r "$ASSETS_JQ" <<<"$resp" >>"$work/assets.raw"
    [ "$n" -gt 0 ] || break
    next=$(jq -r 'if (.assets | type) == "object" then (.assets.nextPage // "") else "" end' <<<"$resp")
    [ -n "$next" ] || [ "$n" -ge "$PAGE_SIZE" ] || break
    page=$((page + 1))
    [ "$page" -le 100000 ] || die "paging did not terminate at page $page"
  done
}

run_join() {
  local work=$1 tol=$2 gstol=$3
  awk -F'\t' -v B64="$B64" -v tol="$tol" -v gstol="$gstol" -v maxfail="$MAX_FAIL" -v CONVFMT=%.12g "${AWK_FUNCS}"'
    function fail(cls, path, detail) {
      nfail[cls]++
      if (shown < maxfail) { shown++; print "FAIL [" cls "] " path ": " detail }
    }
    NR == FNR {
      if (!($1 in msec)) { order[++nm] = $1 }
      msec[$1] = $2 + 0; mlat[$1] = $3 + 0; mlon[$1] = $4 + 0
      mdesc[$1] = $5; mfav[$1] = $6; march[$1] = $7; mpath[$1] = $8
      next
    }
    {
      total++
      # one asset can be listed twice (Immich 3.4.3: the main listing already
      # contains archived assets, and the archive listing returns them again;
      # probe 2026-12-19, 1,400 of 1,400): every asset is judged once, by id
      if ($2 != "" && ($2 in seenid)) { repeated++; next }
      if ($2 != "") seenid[$2] = 1
      assets++
      h = checksum_hex($1)
      if (h == "") { nochecksum++; next }
      if (!(h in msec)) { foreign++; next }
      if (h in joined) { twice++; next }
      joined[h] = 1
      nj++
      p = mpath[h]
      if (march[h] == "true") sarch++
      if (msec[h] > 0) {
        a = iso_epoch($4); if (a == "") a = iso_epoch($3)
        if (a == "") { tunread++; fail("TIME-UNREADABLE", p, "Immich dates do not parse: fileCreatedAt=" $3 " exif=" $4) }
        else {
          d = a - msec[h]; if (d < 0) d = -d
          if (d <= tol) tagree++
          else { tdiff++; fail("TIME", p, "sidecar " msec[h] " vs Immich " a " (" d " s off)") }
        }
      } else tnone++
      if (mlat[h] != 0 || mlon[h] != 0) {
        gps++
        if ($5 == "" || $6 == "") { gmiss++; fail("GPS-MISSING", p, "sidecar " mlat[h] "," mlon[h] ", Immich has none") }
        else {
          dl = $5 - mlat[h]; if (dl < 0) dl = -dl
          dn = $6 - mlon[h]; if (dn < 0) dn = -dn
          if (dl <= gstol && dn <= gstol) gagree++
          else { gdiff++; fail("GPS-DIFFERS", p, "sidecar " mlat[h] "," mlon[h] " vs Immich " $5 "," $6) }
        }
      }
      if (mdesc[h] != "" && $7 != mdesc[h]) { ddiff++; fail("DESCRIPTION", p, "the sidecar has a description, Immich differs") }
      if (mfav[h] == "true" && $8 != "true") { fdiff++; fail("FAVORITE", p, "the sidecar says favorited, Immich does not") }
    }
    END {
      for (i = 1; i <= nm; i++)
        if (!(order[i] in joined)) { miss++; fail("MISSING", mpath[order[i]], "content sha1 " order[i] " is in no Immich asset") }
      bad = miss + tdiff + tunread + gmiss + gdiff + ddiff + fdiff
      printf "AUDIT media=%d joined=%d missing_in_immich=%d time_agree=%d time_differs=%d time_unreadable=%d time_no_sidecar=%d gps_sidecar=%d gps_agree=%d gps_missing=%d gps_differs=%d description_differs=%d favorite_differs=%d sidecar_archived=%d immich_assets=%d immich_listing_repeats=%d immich_without_checksum=%d immich_same_content_twice=%d immich_other_content=%d\n", nm, nj + 0, miss + 0, tagree + 0, tdiff + 0, tunread + 0, tnone + 0, gps + 0, gagree + 0, gmiss + 0, gdiff + 0, ddiff + 0, fdiff + 0, sarch + 0, assets + 0, repeated + 0, nochecksum + 0, twice + 0, foreign + 0
      if (shown >= maxfail) printf "NOTE further failures are not listed (cap %d)\n", maxfail
      exit (bad > 0) ? 1 : 0
    }' "$work/media.tsv" "$work/assets.raw"
}

PHOTOS=""
declare -A SIDE=()

main() {
  case ${1:-} in
  --help | -h) usage ;;
  --iso-epoch)
    [ $# -ge 2 ] || die "usage: $0 --iso-epoch <timestamp>"
    awk -v s="$2" "${AWK_FUNCS}"'BEGIN { print iso_epoch(s) }'
    exit 0
    ;;
  esac
  local root="" src=auto tol=1 gstol=0.0001 report="" no_report=0
  while [ $# -gt 0 ]; do
    case $1 in
    --source)
      src=${2:-}
      shift 2
      ;;
    --time-tol)
      tol=${2:-}
      shift 2
      ;;
    --gps-tol)
      gstol=${2:-}
      shift 2
      ;;
    --report)
      report=${2:-}
      shift 2
      ;;
    --no-report)
      no_report=1
      shift
      ;;
    -*) die "unknown argument: $1 (see --help)" ;;
    *)
      [ -z "$root" ] || die "one staging directory only (got $root and $1)"
      root=$1
      shift
      ;;
    esac
  done
  [ -n "$root" ] || die "usage: $0 <staging-dir> [--source auto|extracted|zips] (see --help)"
  [ -d "$root" ] || die "staging directory not found: $root"
  case $src in auto | extracted | zips) ;; *) die "--source must be auto, extracted or zips (got: $src)" ;; esac
  [[ $tol =~ ^[0-9]+$ ]] && [[ $gstol =~ ^[0-9]+([.][0-9]+)?$ ]] ||
    die "--time-tol is whole seconds and --gps-tol a non-negative number of degrees"
  command -v jq >/dev/null 2>&1 || die "jq is required"
  command -v curl >/dev/null 2>&1 || die "curl is required"
  load_api

  local work rc=0
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  HDRFILE=$work/hdr
  printf 'x-api-key: %s\n' "$APIKEY" >"$HDRFILE"
  chmod 600 "$HDRFILE"

  case $src in
  auto | extracted)
    local d
    for d in "$root/extracted/Takeout/Google Photos" "$root/extracted/Google Photos" "$root/Google Photos"; do
      [ -d "$d" ] && {
        PHOTOS=$d
        break
      }
    done
    ;;
  esac
  if [ -n "$PHOTOS" ]; then
    log "source: extracted Photos tree $PHOTOS"
    index_extracted "$work"
  elif [ "$src" = extracted ]; then
    die "no extracted Photos tree under $root — extract the product first: bash scripts/takeout-extract.sh $root --members 'Takeout/Google Photos/*'"
  else
    [ -d "$root/zips" ] || die "no extracted Photos tree and no zips/ under $root"
    log "source: zips (streamed member by member; an extract is faster)"
    index_zips "$root" "$work"
  fi

  : >"$work/assets.raw"
  fetch_assets default "$work"
  fetch_assets archive "$work"

  local out
  out=$(run_join "$work" "$tol" "$gstol") || rc=$?
  echo "$out"
  if [ "$ARCHIVE_DENIED" = 1 ]; then
    echo "WARN archive not covered: a media file the import put in the Immich archive reads as missing above"
  fi
  if [ "$rc" -eq 0 ]; then
    echo "VERDICT PASS (time tolerance ${tol} s, GPS tolerance ${gstol} deg)"
  else
    echo "VERDICT FAIL"
  fi

  if [ "$no_report" -eq 0 ]; then
    [ -n "$report" ] || {
      mkdir -p "$root/logs" && chmod 700 "$root/logs"
      report=$root/logs/audit-immich-$(date +%Y%m%dT%H%M%S).txt
    }
    {
      echo "# takeout-audit-immich report $(date '+%F %T') source=$src staging=$root"
      echo "$out"
    } >"$report"
    log "report: $report"
  fi
  exit "$rc"
}

# --- selftest (hermetic: fixtures under XDG_CACHE_HOME, curl stubbed on PATH) ---
selftest() {
  local fx=${XDG_CACHE_HOME:-$HOME/.cache}/takeout-audit-immich-selftest
  local rc=0 out st pages P RUN_RC=0
  rm -rf "$fx"
  st=$fx/stage
  pages=$fx/pages
  P=$st/extracted/Takeout/Google\ Photos/Photos\ from\ 2020
  mkdir -p "$P" "$st/logs" "$fx/bin" "$pages"

  t() {
    # name, want-rc, [fixed strings the output must carry]
    local name=$1 want=$2 pat ok=1
    shift 2
    [ "$want" = "$RUN_RC" ] || ok=0
    for pat in "$@"; do
      grep -qF -- "$pat" "$out" || ok=0
    done
    if [ "$ok" = 1 ]; then
      echo "leg $name: OK"
    else
      echo "leg $name: FAIL (want rc $want, got $RUN_RC; patterns: $*)"
      sed -n '1,12p' "$out" | sed 's/^/    /'
      rc=1
    fi
  }

  b64_of() {
    # base64 of the SHA-1 of $1, the way Immich stores a checksum
    local hex esc
    hex=$(printf '%s' "$1" | sha1sum | cut -d' ' -f1)
    esc=$(printf '%s' "$hex" | sed 's/\([0-9a-f]\{2\}\)/\\x\1/g')
    # shellcheck disable=SC2059 # the format carries the \xNN escapes of the digest
    printf "${esc}X" | head -c 20 | base64 -w0
  }

  asset() {
    # id content exif-date [lat lon [description favorite]]
    local gps="" desc=${6:-} fav=${7:-false}
    [ -n "${4:-}" ] && gps=",\"latitude\":$4,\"longitude\":$5"
    printf '{"id":"%s","checksum":"%s","fileCreatedAt":"2020-09-13T12:26:40.000Z","exifInfo":{"dateTimeOriginal":"%s"%s},"description":"%s","isFavorite":%s,"isArchived":false}' \
      "$1" "$(b64_of "$2")" "$3" "$gps" "$desc" "$fav"
  }

  side() { printf '%s' "$2" >"$P/$1"; }
  A=$(printf 'photo-a')
  B=$(printf 'photo-b')
  C=$(printf 'photo-c')
  D=$(printf 'photo-d')
  E=$(printf 'video-e')
  printf '%s' "$A" >"$P/a.jpg"
  printf '%s' "$B" >"$P/b.jpg"
  printf '%s' "$C" >"$P/c.jpg"
  printf '%s' "$D" >"$P/d.jpg"
  # a component without an extension, as Takeout ships a motion photo video;
  # the JSON beside it belongs to a sibling whose name is longer
  printf '%s' "$E" >"$P/PXL_motion.MP"
  printf '%s' '{"photoTakenTime":{"timestamp":"1600000300"},"geoDataExif":{"latitude":52.2,"longitude":21.2}}' >"$P/PXL_motion.MP.jpg.supplemental-metadata.json"
  side a.jpg.supplemental-metadata.json '{"title":"a","description":"hello","photoTakenTime":{"timestamp":"1600000000"},"geoDataExif":{"latitude":52.1,"longitude":21.0},"favorited":true}'
  side b.jpg.supplemental-metadata.json '{"photoTakenTime":{"timestamp":"1600000100"},"geoDataExif":{"latitude":0,"longitude":0},"geoData":{"latitude":0,"longitude":0}}'
  side c.jpg.supplemental-metadata.json '{"photoTakenTime":{"timestamp":"1600000200"},"geoData":{"latitude":52.2,"longitude":21.2}}'
  side d.jpg.json '{"photoTakenTime":{"timestamp":"1600000300"},"archived":false}'

  # stub curl: answers /api/search/metadata from $pages, records its argv.
  # Its interpreter is the running bash (there is no /usr/bin/env in a build
  # sandbox, the same reason the flake check rewrites this script's shebang).
  cat >"$fx/bin/curl" <<'STUB'
#!@BASH@
set -u
dir=@FX@/pages
body=; prev=; hdr=
for a in "$@"; do
  [ "$prev" = "-d" ] && body=$a
  case $a in @*) hdr=${a#@} ;; esac
  prev=$a
done
printf '%s\n' "$*" >>"$dir/calls.log"
if [ -n "$hdr" ]; then
  if [ "$(stat -c %a "$hdr")" = 600 ] && grep -q '^x-api-key: k-test$' "$hdr"; then echo ok >>"$dir/hdr.ok"; else echo bad >>"$dir/hdr.bad"; fi
fi
[ -f "$dir/unreachable" ] && exit 7
case $body in
  *'"visibility":"archive"'*)
    if [ -f "$dir/archive.deny" ]; then printf '{"message":"Elevated permission is required"}\n401'; exit 0; fi
    f=$dir/archive.json ;;
  *'"page":1'*) f=$dir/page-1.json ;;
  *'"page":2'*) f=$dir/page-2.json ;;
  *) f= ;;
esac
if [ -n "$f" ] && [ -f "$f" ]; then cat "$f"; printf '\n200'; else printf '{"message":"no stub page"}\n500'; fi
STUB
  sed -i -e "s|@FX@|$fx|g" -e "s|@BASH@|$BASH|g" "$fx/bin/curl"
  chmod +x "$fx/bin/curl"

  # happy fixtures: a described+favorited+GPS, b time only, c GPS from geoData,
  # d archived in Immich, on the archive page, e the extension-less component.
  E_ASSET=$(asset id-e "$E" 2020-09-13T14:31:40.000+02:00)
  page2() {
    local items
    items=$(
      IFS=,
      printf '%s' "$*"
    )
    printf '{"assets":{"items":[%s]}}' "$items" >"$pages/page-2.json"
  }
  C_ASSET=$(asset id-c "$C" 2020-09-13T14:30:00.000+02:00 52.2 21.2)
  D_ASSET=$(asset id-d "$D" 2020-09-13T14:31:40.000+02:00)
  pages_ok() {
    printf '{"assets":{"items":[%s,%s],"nextPage":"2"}}' \
      "$(asset id-a "$A" 2020-09-13T14:26:40.000+02:00 52.1 21.0 hello true)" \
      "$(asset id-b "$B" 2020-09-13T14:28:20.000+02:00)" >"$pages/page-1.json"
    page2 "$C_ASSET" "$E_ASSET"
    printf '{"assets":{"items":[%s]}}' "$D_ASSET" >"$pages/archive.json"
  }

  run() {
    # runs the audit as a child process against the stub; RUN_RC is its status
    RUN_RC=0
    PATH="$fx/bin:$PATH" IMMICH_URL=http://immich.test IMMICH_API_KEY=k-test \
      bash "$SELF_DIR/$(basename "$0")" --no-report "$@" >"$fx/out" 2>&1 || RUN_RC=$?
    out=$fx/out
  }

  : >"$pages/calls.log"
  pages_ok
  run "$st"
  t happy-all-agree 0 "AUDIT media=5 joined=5 missing_in_immich=0 time_agree=4 time_differs=0 time_unreadable=0 time_no_sidecar=1 gps_sidecar=2 gps_agree=2 gps_missing=0 gps_differs=0 description_differs=0 favorite_differs=0" "VERDICT PASS"
  t extension-less-component-is-media-without-sidecar 0 "LIST media=5 sidecars=5 unusual_names=1" "time_no_sidecar=1 "
  if [ -s "$pages/hdr.ok" ] && [ ! -s "$pages/hdr.bad" ]; then echo "leg key-header-file-0600: OK"; else
    echo "leg key-header-file-0600: FAIL"
    rc=1
  fi
  if grep -q 'k-test' "$pages/calls.log"; then
    echo "leg key-never-in-argv: FAIL (the stub saw the key in its arguments)"
    rc=1
  else echo "leg key-never-in-argv: OK"; fi
  n=$(grep -c '"page":1' "$pages/calls.log" || true)
  if [ "$n" = 2 ] && grep -q '"page":2' "$pages/calls.log"; then echo "leg paging-follows-nextPage-per-visibility: OK"; else
    echo "leg paging-follows-nextPage-per-visibility: FAIL (page-1 calls: $n)"
    rc=1
  fi

  # taken time off by 5 s
  printf '{"assets":{"items":[%s,%s],"nextPage":"2"}}' \
    "$(asset id-a "$A" 2020-09-13T14:26:40.000+02:00 52.1 21.0 hello true)" \
    "$(asset id-b "$B" 2020-09-13T14:28:25.000+02:00)" >"$pages/page-1.json"
  run "$st"
  t time-differs-fails 1 "FAIL [TIME] " "b.jpg: sidecar 1600000100 vs Immich 1600000105 (5 s off)"
  run "$st" --time-tol 5
  t time-tolerance-accepted 0 "time_differs=0"

  # GPS in the sidecar, none in Immich; then a different place
  page2 "$(asset id-c "$C" 2020-09-13T14:30:00.000+02:00)" "$E_ASSET"
  run "$st"
  t gps-missing-fails 1 "FAIL [GPS-MISSING] " "c.jpg: sidecar 52.2,21.2, Immich has none"
  page2 "$(asset id-c "$C" 2020-09-13T14:30:00.000+02:00 52.9 21.2)" "$E_ASSET"
  run "$st"
  t gps-differs-fails 1 "FAIL [GPS-DIFFERS] " "c.jpg: sidecar 52.2,21.2 vs Immich 52.9,21.2"

  # c.jpg in agreement again; d.jpg now in no Immich asset (archive page empty)
  page2 "$C_ASSET" "$E_ASSET"
  printf '{"assets":{"items":[]}}' >"$pages/archive.json"
  run "$st"
  t media-missing-fails 1 "FAIL [MISSING] " "d.jpg: content sha1 " "missing_in_immich=1 "

  pages_ok
  sed -i 's/"description":"hello"/"description":""/' "$pages/page-1.json"
  run "$st"
  t description-differs-fails 1 "FAIL [DESCRIPTION] " "a.jpg: the sidecar has a description"

  pages_ok
  sed -i 's/"isFavorite":true/"isFavorite":false/' "$pages/page-1.json"
  run "$st"
  t favorite-differs-fails 1 "FAIL [FAVORITE] " "a.jpg: the sidecar says favorited"

  # an asset the archive listing returns again, although the main listing
  # already holds it: one asset, judged once
  pages_ok
  page2 "$C_ASSET" "$D_ASSET" "$E_ASSET"
  run "$st"
  t repeated-listing-row-counts-once 0 "AUDIT media=5 joined=5" "immich_assets=5 " "immich_listing_repeats=1 " "immich_same_content_twice=0 " "VERDICT PASS"

  # a key that cannot list the archive: WARN, verdict from what was covered
  pages_ok
  page2 "$C_ASSET" "$D_ASSET" "$E_ASSET"
  touch "$pages/archive.deny"
  run "$st"
  t archive-blind-is-a-warning 0 "WARN archive not covered" "VERDICT PASS"
  rm -f "$pages/archive.deny"

  # archived on both sides, reached through the archive page
  pages_ok
  side d.jpg.json '{"photoTakenTime":{"timestamp":"1600000300"},"archived":true}'
  run "$st"
  t archived-asset-joined 0 "AUDIT media=5 joined=5" "sidecar_archived=1" "VERDICT PASS"
  side d.jpg.json '{"photoTakenTime":{"timestamp":"1600000300"},"archived":false}'

  # Immich not answering is no verdict
  touch "$pages/unreachable"
  run "$st"
  t immich-unreachable-is-no-verdict 2 "did not answer"
  rm -f "$pages/unreachable"

  # zero media is never a pass
  mkdir -p "$fx/empty/extracted/Takeout/Google Photos"
  run "$fx/empty"
  t zero-media-never-passes 2 "zero media is never a pass"

  # usage
  run
  t usage-error 2 "usage:"
  run "$st" --source bogus
  t bad-source-rejected 2 "--source must be"

  # zips source: the Photos product is audited, a Drive image is not media here
  st2=$fx/zstage
  mkdir -p "$st2/zips" "$fx/zsrc/Takeout/Google Photos/Photos from 2020" "$fx/zsrc/Takeout/Drive"
  printf '%s' "$A" >"$fx/zsrc/Takeout/Google Photos/Photos from 2020/a.jpg"
  printf '%s' '{"photoTakenTime":{"timestamp":"1600000000"},"geoDataExif":{"latitude":52.1,"longitude":21.0},"description":"hello","favorited":true}' >"$fx/zsrc/Takeout/Google Photos/Photos from 2020/a.jpg.supplemental-metadata.json"
  printf 'drive image' >"$fx/zsrc/Takeout/Drive/x.jpg"
  (cd "$fx/zsrc" && zip -qr "$st2/zips/takeout-001.zip" Takeout)
  run "$st2" --source zips
  t zips-source-joins 0 "AUDIT media=1 joined=1 missing_in_immich=0 time_agree=1" "gps_agree=1" "VERDICT PASS"
  run "$st2" --source extracted
  t extracted-source-refuses-without-tree 2 "no extracted Photos tree"

  # date arithmetic against coreutils date
  local s a b dates_ok=1 n
  for s in '2020-09-13T12:26:40.000Z' '2020-09-13T14:26:40.000+02:00' '2020-09-13 14:26:40.123456-05:30' \
    '1970-01-01T00:00:00Z' '2024-02-29T23:59:59+00:00' '1999-12-31T23:59:59.999-11:00' '2026-12-19T01:02:03.456789+05:45'; do
    a=$(bash "$SELF_DIR/$(basename "$0")" --iso-epoch "$s" || true)
    b=$(date -u -d "$s" +%s || true)
    if [ "$a" != "$b" ]; then
      echo "leg iso-epoch-vs-date: FAIL ($s -> $a, date says $b)"
      dates_ok=0
    fi
  done
  [ "$dates_ok" = 1 ] && echo "leg iso-epoch-vs-date: OK" || rc=1
  if [ "$(bash "$SELF_DIR/$(basename "$0")" --iso-epoch 'not a date')" = "" ]; then
    echo "leg iso-epoch-rejects-garbage: OK"
  else
    echo "leg iso-epoch-rejects-garbage: FAIL"
    rc=1
  fi

  [ "$rc" -eq 0 ] && echo "PASS: takeout-audit-immich selftest" || echo "FAIL: takeout-audit-immich selftest"
  exit "$rc"
}

if [ "${1:-}" = "--selftest" ]; then
  selftest
else
  main "$@"
fi
