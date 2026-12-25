#!/usr/bin/env bash
# takeout-download.sh — manifest-driven Google Takeout bulk downloader.
#
# Part of the Google account retirement pipeline (plan:
# docs/planning/2026-11-11_09-30_google-takeout-retirement-pipeline.md).
# Downloads the 23-part 880 GB export into a pool staging root with
# per-part resume, stall detection, and a size-band sanity gate. The REAL
# integrity gate is `scripts/takeout-verify.sh` (unzip CRC + product
# coverage) — sizes here only catch grossly wrong fetches before we burn
# link re-downloads.
#
# Usage:
#   bash scripts/takeout-download.sh <staging-dir> init     # write manifests (idempotent)
#   bash scripts/takeout-download.sh <staging-dir> start    # download/resume all missing parts
#   bash scripts/takeout-download.sh <staging-dir> status   # per-part size-band report
#   bash scripts/takeout-download.sh <staging-dir> render-page  # download-all.html for the owner's browser
#   bash scripts/takeout-download.sh --selftest
#
# Owner handoff (D3): place into the staging root BEFORE start — EITHER:
#   urls.txt     23 download links, one per line, in Takeout page order, OR
#   links.html   the saved Takeout "manage archives" page (Ctrl+S while logged
#               in as the account) — `start` extracts the download hrefs into
#                urls.txt itself (page order preserved, entities decoded)
#   cookies.txt  Netscape-format cookies for takeout.google.com (0600; export
#               with a LOCAL-ONLY browser cookie exporter while on the page)
# Never paste links/cookies into a shell/chat. Links have a limited re-download
# count — this script resumes byte ranges and never re-fetches completed parts.
set -euo pipefail

readonly DEFAULT_ATTEMPTS=40

die() {
  echo "takeout-download: ERROR: $*" >&2
  exit 1
}
log() { echo "[$(date '+%F %T')] $*"; }

# --- embedded export manifest (from the Takeout summary page 2026-11-10) ---
# part <space> expected-size-string (units as printed by Google; band-checked)
readonly PARTS_MANIFEST='
1 550.6 MB
2 43.34 GB
3 44.41 GB
4 41.83 GB
5 839 MB
6 50.01 GB
7 50 GB
8 50 GB
9 50 GB
10 49.62 GB
11 226.2 MB
12 LESS1MB
13 LESS1MB
14 49.97 GB
15 50 GB
16 49.96 GB
17 49.94 GB
18 50 GB
19 50 GB
20 49.98 GB
21 50 GB
22 50 GB
23 49 GB'

# expected-size-spec -> bytes_lo bytes_hi. Plain integers (from the page's
# data-size attributes) are EXACT: lo == hi. String units get a ±15% band;
# CRC + count gates in takeout-verify.sh are the real integrity check.
size_band() {
  local spec=$1 lo hi
  case $spec in
  LESS1MB)
    lo=1
    hi=1600000
    ;;
  '' | *[!0-9]*)
    local amount unit
    amount=$(echo "$spec" | awk '{print $1}')
    unit=$(echo "$spec" | awk '{print $2}')
    case $unit in
    GB) amount=$(awk -v a="$amount" 'BEGIN { printf "%.0f", a * 1000000000 }') ;;
    MB) amount=$(awk -v a="$amount" 'BEGIN { printf "%.0f", a * 1000000 }') ;;
    KB) amount=$(awk -v a="$amount" 'BEGIN { printf "%.0f", a * 1000 }') ;;
    *) die "unknown size unit in manifest: $spec" ;;
    esac
    lo=$(awk -v a="$amount" 'BEGIN { printf "%.0f", a * 0.85 }')
    hi=$(awk -v a="$amount" 'BEGIN { printf "%.0f", a * 1.15 }')
    ;;
  *)
    lo=$spec
    hi=$spec
    ;;
  esac
  echo "$lo $hi"
}

init_staging() {
  local root=$1 seed=${2:-}
  mkdir -p "$root"/{zips,logs,extracted}
  chmod 700 "$root" "$root"/{zips,logs,extracted}
  if [ ! -f "$root/parts.tsv" ]; then
    printf '# part\texpected\tfilename\n' >"$root/parts.tsv"
    if [ "$seed" != "--no-manifest" ]; then
      while IFS= read -r mline; do
        [ -n "$mline" ] || continue
        echo "${mline/ /$'\t'}" >>"$root/parts.tsv"
      done <<<"$PARTS_MANIFEST"
    fi
  fi
  [ -f "$root/urls.txt" ] || printf '# one download link per line, Takeout page order (owner handoff)\n' >"$root/urls.txt"
  [ -f "$root/urls.txt" ] && chmod 600 "$root/urls.txt" 2>/dev/null || true
  [ -f "$root/links.html" ] && chmod 600 "$root/links.html" 2>/dev/null || true
  local nparts_total
  nparts_total=$(awk 'NF && !/^#/ { n++ } END { print n + 0 }' "$root/parts.tsv")
  log "staging ready at $root (parts.tsv: $nparts_total parts)"
}

# relative takeout URIs (takeout/download?...) -> absolute, line-wise, no-op for http(s)
absolutize() {
  awk '{ if ($0 ~ /^https?:/) print; else printf "https://takeout.google.com/%s\n", $0 }'
}

# build urls.txt from a saved Takeout page if the owner dropped links.html.
# Prefers data-download-uri attributes (exactly the part buttons, page order,
# excludes the href-only "See report" link); falls back to href forms.
extract_links() {
  local root=$1
  local html=$root/links.html
  local urls=$root/urls.txt
  local n uris
  n=$(grep -c '^[[:space:]]*https\?://' "$urls" 2>/dev/null || true)
  [ "$n" -gt 0 ] && return 0
  [ -f "$html" ] || return 1
  uris=$(grep -o 'data-download-uri="[^"]*"' "$html" |
    sed 's/^data-download-uri="//; s/"$//; s/&amp;/\&/g' | absolutize)
  if [ -z "$uris" ]; then
    uris=$(grep -o 'takeout/download?[^"'\''<> ]*' "$html" |
      sed 's/&amp;/\&/g' | awk '!seen[$0]++' | absolutize)
    [ -n "$uris" ] || {
      log "WARN: no takeout download links found in $html"
      return 1
    }
    log "WARN: page carried only href forms — verify the count excludes the See-report link"
  fi
  {
    echo '# extracted from links.html (page order preserved) — hand-verify the count'
    echo "$uris"
  } >"$urls"
  chmod 600 "$urls"
  log "extracted $(grep -c '^[[:space:]]*https' "$urls" || true) download link(s) from links.html -> urls.txt"
}

# ingest a saved manage-archives page INTO exact manifests: rewrites urls.txt
# AND parts.tsv from the data-download-uri / data-size / data-filename triplets
# (exact byte sizes beat the embedded rounded manifest; filenames recorded).
ingest_html() {
  local root=$1
  local html=$root/links.html
  local triples count
  [ -f "$html" ] || die "no $html to ingest"
  chmod 600 "$html"
  triples=$(paste -d'\t' \
    <(grep -o 'data-download-uri="[^"]*"' "$html" | sed 's/^data-download-uri="//; s/"$//; s/&amp;/\&/g' | absolutize) \
    <(grep -o 'data-size="[^"]*"' "$html" | sed 's/^data-size="//; s/"$//') \
    <(grep -o 'data-filename="[^"]*"' "$html" | sed 's/^data-filename="//; s/"$//'))
  count=$(echo "$triples" | wc -l)
  [ "$count" -ge 1 ] || die "no data-download-uri triplets in $html (is this the manage-archives page?)"
  {
    echo '# one download link per line, Takeout page order (ingested from links.html)'
    echo "$triples" | awk -F'\t' '{print $1}'
  } >"$root/urls.txt"
  printf '# part\texpected\tfilename\n' >"$root/parts.tsv"
  echo "$triples" | awk -F'\t' '{ printf "%d\t%s\t%s\n", NR, $2, $3 }' >>"$root/parts.tsv"
  chmod 600 "$root/urls.txt" "$root/parts.tsv"
  log "ingested $count part(s) from links.html: urls.txt + parts.tsv (exact sizes + filenames)"
}

# text -> HTML text or attribute content
html_escape() {
  sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g'
}

# Owner download page: one link per part in Takeout page order and a button
# that starts them one after another (Google lets a download start only from
# the logged-in browser, so the owner opens this page there). The page
# carries the signed download URLs: it lives in the staging root at 0600 and
# nowhere else. render_page is also the end of ingest-html.
render_page() {
  local root=$1
  local out=$root/download-all.html nurls nparts
  [ -s "$root/urls.txt" ] || die "no $root/urls.txt to render (owner handoff first: urls.txt, or links.html + ingest-html)"
  [ -s "$root/parts.tsv" ] || die "no $root/parts.tsv (run init or ingest-html first)"
  nurls=$(grep -c '^[[:space:]]*https\?://' "$root/urls.txt" || true)
  nparts=$(awk 'NF && !/^#/ { n++ } END { print n + 0 }' "$root/parts.tsv")
  [ "$nurls" -ge 1 ] || die "urls.txt has no download links"
  [ "$nurls" -eq "$nparts" ] || die "urls.txt has $nurls links but parts.tsv lists $nparts parts: refusing to pair a link with the wrong part"
  (
    umask 077
    {
      printf '<!DOCTYPE html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n<title>Takeout: download all %d parts</title>\n' "$nparts"
      cat <<'CSS'
<style>
body { font-family: system-ui, sans-serif; max-width: 60em; margin: 2em auto; padding: 0 1em; line-height: 1.5; }
li { margin: .35em 0; }
.warn { background: #fff4d6; border: 1px solid #e0b94d; padding: .6em 1em; }
code { background: #f2f2f2; padding: 0 .3em; }
button { font: inherit; padding: .4em 1em; cursor: pointer; }
#progress { margin-left: .8em; }
</style>
</head>
<body>
CSS
      printf '<h1>Takeout: %d parts, in order</h1>\n' "$nparts"
      printf '<p class="warn"><b>Before clicking:</b> set this browser download folder to<br><code>%s</code></p>\n' "$(html_escape <<<"$root/zips")"
      printf '<p><button id="all" type="button">Download all %d parts</button><span id="progress"></span><br>\n<small>The browser asks once whether this page may download several files: allow it. Each part starts a few seconds after the one before. The single links in the list stay the fallback.</small></p>\n<ol>\n' "$nparts"
      # part i of parts.tsv pairs with link i of urls.txt (both in Takeout page order)
      paste -d '\t' <(grep '^[[:space:]]*https\?://' "$root/urls.txt") \
        <(awk -F'\t' 'NF && !/^#/ { print $2 "\t" $3 }' "$root/parts.tsv") |
        awk -F'\t' '
          function esc(s) { gsub(/&/, "\\&amp;", s); gsub(/</, "\\&lt;", s); gsub(/>/, "\\&gt;", s); gsub(/"/, "\\&quot;", s); return s }
          { name = ($3 == "" ? sprintf("part-%02d.zip", NR) : $3)
            printf "<li><a href=\"%s\" download>part %d - %s - %s</a></li>\n", esc($1), NR, esc(name), esc($2) }'
      cat <<'JS'
</ol>
<script>
(function () {
  var links = document.querySelectorAll('a[download]');
  var i = 0;
  var progress = document.getElementById('progress');
  function startNext() {
    if (i >= links.length) { progress.textContent = 'all ' + links.length + ' started; check the folder'; return; }
    progress.textContent = 'starting part ' + (i + 1) + ' of ' + links.length;
    links[i].click();
    i += 1;
    setTimeout(startNext, 4000);
  }
  document.getElementById('all').addEventListener('click', startNext);
})();
</script>
</body>
</html>
JS
    } >"$out"
  ) || die "cannot write $out"
  log "wrote $out ($nparts link(s), mode 0600): open it in the logged-in browser with the download folder set to $root/zips, then Download all"
}

cmd_status() {
  local root=$1 total=0 ok=0 spec lo hi size name state filename
  [ -d "$root/zips" ] || die "no staging at $root (run init first)"
  while IFS=$'	' read -r part spec filename; do
    case $part in '' | '#'*) continue ;; esac
    total=$((total + 1))
    name=$(printf 'part-%02d.zip' "$part")
    size=0
    [ -f "$root/zips/$name" ] && size=$(stat -c %s "$root/zips/$name")
    read -r lo hi <<<"$(size_band "$(echo "$spec" | awk '{print $1}')")"
    if [ "$size" -ge "$lo" ] && [ "$size" -le "$hi" ]; then
      state=OK
      ok=$((ok + 1))
    elif [ "$size" -eq 0 ]; then
      state=MISSING
    else state="IN-BAND? ($size bytes, band $lo..$hi)"; fi
    printf '%-14s %12s bytes  %-8s %s\n' "$name" "$size" "$state" "${filename:-}"
  done <"$root/parts.tsv"
  log "parts in band: $ok/$total"
  [ "$ok" -eq "$total" ]
}

cmd_start() {
  local root=$1 attempts=${2:-$DEFAULT_ATTEMPTS}
  local urls=$root/urls.txt cookies=$root/cookies.txt
  extract_links "$root" || true
  [ -f "$urls" ] || die "urls.txt missing in $root — owner handoff (D3) not done (links.html not found either)"
  local nurls
  nurls=$(grep -c '^[[:space:]]*https\?://' "$urls" || true)
  local nparts
  nparts=$(awk 'NF && !/^#/ { n++ } END { print n + 0 }' "$root/parts.tsv")
  [ "$nurls" -eq "$nparts" ] || die "urls.txt has $nurls links but manifest expects $nparts parts"
  local cookie_args=()
  if [ -f "$cookies" ]; then
    chmod 600 "$cookies"
    cookie_args=(-b "$cookies")
    log "using session cookies from $cookies"
  else
    log "WARN: no cookies.txt — proceeding WITHOUT auth (works only for pre-signed links)"
  fi

  local part spec filename name url attempt rc size lo hi
  while IFS=$'\t' read -r part spec filename; do
    case $part in '' | '#'*) continue ;; esac
    name=$(printf 'part-%02d.zip' "$part")
    url=$(sed -n '/^[[:space:]]*https\?:\/\//p' "$urls" | sed -n "${part}p")
    read -r lo hi <<<"$(size_band "$(echo "$spec" | awk '{print $1}')")"

    size=0
    [ -f "$root/zips/$name" ] && size=$(stat -c %s "$root/zips/$name")
    if [ "$size" -ge "$lo" ] && [ "$size" -le "$hi" ]; then
      log "$name already complete ($size bytes) — skip"
      continue
    fi
    log "$name: downloading (band $lo..$hi bytes) from part-$part link"
    attempt=1
    while [ "$attempt" -le "$attempts" ]; do
      if curl --fail --location --continue-at - \
        --connect-timeout 30 --speed-time 300 --speed-limit 10240 \
        --retry 5 --retry-delay 15 --retry-all-errors \
        --silent --show-error \
        -A 'Mozilla/5.0 (X11; Linux x86_64) Takeout-bulk-download' \
        "${cookie_args[@]}" \
        --output "$root/zips/$name.part" "$url" 2>>"$root/logs/download.log"; then
        rc=0
      else
        rc=$?
      fi
      # promote the .part file so resume continues from real bytes
      if [ -f "$root/zips/$name.part" ]; then
        mv -f "$root/zips/$name.part" "$root/zips/$name"
      fi
      size=0
      [ -f "$root/zips/$name" ] && size=$(stat -c %s "$root/zips/$name")
      if [ "$size" -ge "$lo" ] && [ "$size" -le "$hi" ]; then
        log "$name: complete ($size bytes)"
        break
      fi
      if [ "$rc" -eq 0 ] && [ "$size" -gt "$hi" ]; then
        die "$name: oversize ($size > band $hi) — refusing to re-fetch (link quota); inspect manually"
      fi
      log "$name: attempt $attempt/$attempts ended rc=$rc size=$size — resuming in 15s" >>"$root/logs/download.log"
      log "$name: attempt $attempt rc=$rc size=$size bytes; resuming"
      attempt=$((attempt + 1))
      sleep 15
    done
    size=0
    [ -f "$root/zips/$name" ] && size=$(stat -c %s "$root/zips/$name")
    if [ "$size" -lt "$lo" ] || [ "$size" -gt "$hi" ]; then
      die "$name: incomplete after $attempts attempts ($size bytes, band $lo..$hi) — rerun start to resume; if the link is exhausted, request a NEW export (plan Phase 1)"
    fi
  done <"$root/parts.tsv"
  log "all parts within size band — run scripts/takeout-verify.sh $root next"
  cmd_status "$root"
}

main() {
  [ $# -ge 2 ] || die "usage: $0 <staging-dir> init [--no-manifest]|start|status|ingest-html|render-page [--attempts N]"
  local root=$1 cmd=$2
  case $cmd in
  init) init_staging "$root" "${3:-}" ;;
  ingest-html)
    init_staging "$root"
    ingest_html "$root"
    render_page "$root"
    ;;
  start)
    local attempts=$DEFAULT_ATTEMPTS
    [ "${3:-}" = "--attempts" ] && attempts=${4:-$DEFAULT_ATTEMPTS}
    init_staging "$root"
    cmd_start "$root" "$attempts"
    ;;
  status) cmd_status "$root" ;;
  render-page) render_page "$root" ;;
  *) die "unknown command: $cmd (init|start|status|ingest-html|render-page)" ;;
  esac
}

# --- selftest (hermetic: fixtures under XDG_CACHE_HOME) ---
selftest() {
  local fx=${XDG_CACHE_HOME:-$HOME/.cache}/takeout-download-selftest st st2 rc=0 r
  rm -rf "$fx"
  st=$fx/stage
  st2=$fx/stage2
  mkdir -p "$st" "$st2"
  check() {
    local name=$1 want=$2 got=$3
    if [ "$want" = "$got" ]; then echo "leg $name: OK"; else
      echo "leg $name: FAIL (want '$want', got '$got')"
      rc=1
    fi
  }
  run() {
    r=0
    bash "$0" "$@" >"$fx/out" 2>&1 || r=$?
  }

  printf '# one link per line\nhttps://takeout.google.com/takeout/download?n=1\nhttps://takeout.google.com/takeout/download?n=2\nhttps://takeout.google.com/takeout/download?n=3\n' >"$st/urls.txt"
  printf '# part\texpected\tfilename\n1\t1 MB\t<b>&one.zip\n2\t2 GB\ttwo.zip\n3\t3 KB\t\n' >"$st/parts.tsv"
  run "$st" render-page
  check render-writes-page 0 "$r"
  check render-mode-600 600 "$(stat -c %a "$st/download-all.html")"
  check render-one-anchor-per-part 3 "$(grep -c '<li><a href="https://takeout.google.com/takeout/download?n=' "$st/download-all.html")"
  check render-page-order "1 2 3" "$(grep -o 'download?n=[0-9]' "$st/download-all.html" | cut -d= -f2 | tr '\n' ' ' | sed 's/ $//')"
  check render-label-names-part-file-size 1 "$(grep -c 'download>part 2 - two.zip - 2 GB</a>' "$st/download-all.html")"
  check render-escapes-html 1 "$(grep -c 'download>part 1 - &lt;b&gt;&amp;one.zip - 1 MB</a>' "$st/download-all.html")"
  check render-default-name-for-manifest-row 1 "$(grep -c 'download>part 3 - part-03.zip - 3 KB</a>' "$st/download-all.html")"
  check render-button-label 1 "$(grep -c '<button id="all" type="button">Download all 3 parts</button>' "$st/download-all.html")"
  check render-button-clicks-every-anchor 1 "$(grep -c "querySelectorAll('a\\[download\\]')" "$st/download-all.html")"

  # a link count that differs from the part count is refused: no page
  printf '# one link per line\nhttps://takeout.google.com/takeout/download?n=1\nhttps://takeout.google.com/takeout/download?n=2\n' >"$st/urls.txt"
  rm -f "$st/download-all.html"
  run "$st" render-page
  check render-count-mismatch-refused 1 "$r"
  check render-count-mismatch-writes-nothing absent "$([ -e "$st/download-all.html" ] && echo present || echo absent)"

  # ingest-html ends with the page: two triplets, two anchors, page order
  printf '<div>acct@gmail.com</div><a data-download-uri="takeout/download?n=7" data-size="7 MB" data-filename="seven.zip">x</a>\n<a data-download-uri="takeout/download?n=8" data-size="8 MB" data-filename="eight.zip">y</a>\n' >"$st2/links.html"
  run "$st2" ingest-html
  check ingest-html-renders-page 0 "$r"
  check ingest-html-page-anchors 2 "$(grep -c '<li><a href="https://takeout.google.com/takeout/download?n=' "$st2/download-all.html")"
  check ingest-html-page-order "7 8" "$(grep -o 'download?n=[0-9]' "$st2/download-all.html" | cut -d= -f2 | tr '\n' ' ' | sed 's/ $//')"

  [ "$rc" -eq 0 ] && echo "PASS: takeout-download selftest" || echo "FAIL: takeout-download selftest"
  exit "$rc"
}

if [ "${1:-}" = "--selftest" ]; then
  selftest
else
  main "$@"
fi
