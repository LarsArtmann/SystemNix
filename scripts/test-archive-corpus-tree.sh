#!/usr/bin/env bash
# Fixture test of scripts/archive-corpus-tree.sh: the REAL corpus reconciler
# runs against a stub curl that records every call and answers from a JSON
# state the test seeds, on fixture trees under a scratch directory.
#
# Usage: test-archive-corpus-tree.sh        (no arguments; the script under
# test is archive-corpus-tree.sh next to this file, where the nix check
# copies both)
#
# Legs:
#   1  dry run: the plan lines of the spec, exit 0, the tree (listing and
#      hashes) and the state untouched, no curl call, no token read;
#      --asset-dirs turns the folder's png into SKIP-asset, without it the
#      png is a document
#   2  write run: the multipart form carries the plan (title, created,
#      correspondent, document type, every tag, the custom_fields JSON with
#      both paths of the byte-identical twins), tags and source_path are
#      created and correspondents never, the token is in no argv, the state
#      file holds sha256 / id / uploaded, the second run is EXISTS
#      everywhere with no call at all, and without the state file the
#      checksum filter finds every document
#   3  a task that fails with duplicate_of: DUPLICATE, state row existing,
#      exit 0; any other task failure: FAILED, exit 2, no state row
#   4  --tag-existing: the PATCH is additive (tags union, both existing
#      custom fields kept, source_path added, none of title / created /
#      correspondent / document_type) and the second run sends no PATCH
#   5  --link: reference, the whole-word negatives (3987 against a word
#      93987722, and a long number inside a longer word), anchored-id (Wise
#      id without transfer-), amount+date (window, FEE- row left out),
#      ambiguous(2), already-linked never rewritten; bank-sync /
#      bank-sync-unmatched / amex tags; the two out files
#   6  --statement-ledger into a scratch sqlite db: one row per statement,
#      INSERT OR IGNORE on the second run, duplicate 0 (uploaded) / 1
#   7  --limit 1 and SKIP-limit for the rest; an unknown argument and a
#      missing --root exit 1 before any call
#   8  --verify: a matching plan is VERIFY-OK everywhere (a DUPLICATE needs
#      no source_path), exit 0; missing tag, no source_path field, a
#      differing created and a differing source_path are the exact
#      VERIFY-DIFF reasons, exit 2; a 404 document is counted under
#      unreadable and is never a VERIFY-DIFF; GET requests only; a plan
#      without document lines exits 1
#   9  --link without --unmatched-out writes the TSV under
#      XDG_STATE_HOME/archive-corpus-tree/ and names it in the summary;
#      with an explicit --unmatched-out nothing is written there
#
# Wired as checks.<system>.archive-corpus-tree-selftest.
# shellcheck disable=SC2016  # jq filters name their own variables in single quotes
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="${here}/archive-corpus-tree.sh"
[[ -r "${SCRIPT}" ]] || {
  echo "FAIL: archive-corpus-tree.sh not readable at ${SCRIPT}" >&2
  exit 1
}

checks=0
# check <label> <command...>: the one pass/fail helper. Every assertion is
# one counted check; the first command that fails ends the test with its
# label (the leg it names is the one that broke) and, when set, $DETAIL.
DETAIL=""
check() {
  local label=$1
  shift
  checks=$((checks + 1))
  if "$@" >/dev/null; then
    echo "ok ${checks}: ${label}"
  else
    echo "FAIL: ${label}${DETAIL:+ (${DETAIL})}" >&2
    exit 1
  fi
}
absent() { ! grep -qF -- "$1"; }
absent_in() { ! grep -qF -- "$1" "$2"; }
# has / lacks / matches <label> <needle> <text>; *_in take a file instead of
# the text.
has() { check "$1: has '$2'" grep -qF -- "$2" <<<"$3"; }
has_in() { check "$1: has '$2' in $3" grep -qF -- "$2" "$3"; }
lacks() { check "$1: lacks '$2'" absent "$2" <<<"$3"; }
lacks_in() { check "$1: lacks '$2' in $3" absent_in "$2" "$3"; }
matches() { check "$1: matches '$2'" grep -qE -- "$2" <<<"$3"; }
eq() { # <label> <got> <want>: got and want are shown when they differ
  DETAIL="got '$2', want '$3'"
  check "$1" test "$2" = "$3"
  DETAIL=""
}
eqc() { # <label> <want> <command...>: the command's output must equal <want>
  local label=$1 want=$2 got
  shift 2
  got=$("$@")
  eq "${label}" "${got}" "${want}"
}
count() { grep -cF -- "$1" <<<"$2" || true; }
count_in() { grep -cF -- "$1" "$2" || true; }
count_re() { grep -cE -- "$1" <<<"$2" || true; }
count_re_in() { grep -cE -- "$1" "$2" || true; }
lines() { wc -l <"$1"; }

scratch="$(mktemp -d "${TMPDIR:-/tmp}/archive-corpus-tree.XXXXXX")"
trap 'rm -rf -- "${scratch}"' EXIT
stub="${scratch}/stub"
mkdir -p "${stub}/bin"
log="${scratch}/curl.log"
err="${scratch}/stderr.log"
stub_state="${scratch}/stub-state.json"
token="${scratch}/paperless.env"
printf 'BANK_SYNC_PAPERLESS_TOKEN=stubtoken\n' >"${token}"

# --- stub curl: logs one INV block per call, answers from the JSON state ----
# The script hands the token over stdin (`curl -K -`), so the stub reads its
# stdin to the end and only ever reports whether the Authorization header was
# there; the token value itself is written nowhere by the stub. Shebang is
# rewritten below to the bash on PATH (/usr/bin/env does not exist in the
# nix build sandbox).
cat >"${stub}/bin/curl" <<'STUB'
#!/STUB_SHEBANG_PLACEHOLDER
set -euo pipefail
log=${STUB_LOG:?stub curl needs STUB_LOG}
state=${STUB_STATE:?stub curl needs STUB_STATE}

reply() { # <http code> <body>: the body goes to curl's -o file, the code to stdout
  if [[ -n ${out} ]]; then printf '%s' "$2" >"${out}"; fi
  printf '%s' "$1"
}
stw() { # <jq options and filter>: rewrites the state through the filter
  local tmp="${state}.new"
  jq "$@" "${state}" >"${tmp}"
  mv -f "${tmp}" "${state}"
}
urldecode() {
  local s=${1//%/\\x}
  printf '%b' "${s}"
}
qparam() { # <name>: the still-encoded value of a query parameter
  local kv
  for kv in ${query//&/ }; do
    if [[ ${kv} == "$1="* ]]; then
      printf '%s' "${kv#*=}"
      return 0
    fi
  done
  return 0
}
unquote() { # a -F value the way curl hands it over: quotes stripped, escapes undone
  local s=$1
  if [[ ${s} == \"*\" ]]; then
    s=${s:1:${#s} - 2}
    s=${s//\\\\/\\}
    s=${s//\\\"/\"}
  fi
  printf '%s' "${s}"
}

argv=("$@")
cfg=$(cat)
out=""
method=""
url=""
data=""
forms=()
while (($#)); do
  case $1 in
  -o | -w | -X | -H | -F | --data-binary | --connect-timeout)
    opt=$1
    val=$2
    shift 2
    ;;
  -s | -S | -sS)
    opt=$1
    val=""
    shift
    ;;
  *)
    opt=""
    val=$1
    shift
    ;;
  esac
  case ${opt} in
  -o) out=${val} ;;
  -X) method=${val} ;;
  --data-binary) data=${val} ;;
  -F) forms+=("${val}") ;;
  "")
    if [[ -z ${url} && ${val} == http* ]]; then url=${val}; fi
    ;;
  esac
done

n=$(grep -c '^INV #' "${log}" 2>/dev/null || true)
n=$((n + 1))
{
  printf 'INV #%d BEGIN\n' "${n}"
  if grep -q '^header = "Authorization: Token [^"]*"$' <<<"${cfg}"; then
    printf 'auth-ok\n'
  else
    printf 'auth-missing\n'
  fi
  for a in "${argv[@]}"; do printf 'ARG [%s]\n' "${a}"; done
  printf 'METHOD %s %s\n' "${method}" "${url}"
  for f in "${forms[@]}"; do
    name=${f%%=*}
    val=${f#*=}
    if [[ ${name} == document ]]; then
      printf 'FORM %s=%s\n' "${name}" "${val}"
      sha=$(sha256sum -- "${val#@}" | cut -d' ' -f1)
      printf 'SHA %s\n' "${sha}"
    else
      printf 'FORM %s=%s\n' "${name}" "$(unquote "${val}")"
    fi
  done
  if [[ -n ${data} ]]; then printf 'BODY %s\n' "${data}"; fi
  printf 'INV END\n'
} >>"${log}"

path=${url#*://}
path=${path#*/}
query=""
if [[ ${path} == *\?* ]]; then
  query=${path#*\?}
  path=${path%%\?*}
fi

# named objects (tags, correspondents, document types, custom fields)
if [[ ${path} =~ ^api/(tags|correspondents|document_types|custom_fields)/$ ]]; then
  ep=${BASH_REMATCH[1]}
  if [[ ${method} == GET ]]; then
    # a paged listing without a name filter: everything the stub knows, one page
    if [[ -z $(qparam name__iexact) ]]; then
      reply 200 "$(jq -c --arg e "${ep}" \
        '{count: ((.names[$e] // []) | length), next: null, results: (.names[$e] // [])}' "${state}")"
      exit 0
    fi
    name=$(urldecode "$(qparam name__iexact)")
    hit=$(jq -c --arg n "${name}" --arg e "${ep}" '(.names[$e] // []) | map(select((.name | ascii_downcase) == ($n | ascii_downcase))) | .[0] // empty' "${state}")
    if [[ -n ${hit} ]]; then
      reply 200 "{\"count\": 1, \"results\": [${hit}]}"
    else
      reply 200 '{"count": 0, "results": []}'
    fi
    exit 0
  fi
  if [[ ${method} == POST ]]; then
    id=$(jq '.nextid' "${state}")
    stw --arg e "${ep}" --argjson id "${id}" --argjson d "${data}" '.nextid += 1 | .names[$e] += [($d + {id: $id})]'
    reply 201 "$(jq -cn --argjson id "${id}" --argjson d "${data}" '$d + {id: $id}')"
    exit 0
  fi
fi

# the checksum filter
if [[ ${method} == GET && ${path} == api/documents/ ]]; then
  docid=$(jq -r --arg s "$(qparam checksum__iexact)" '.checksums[$s] // empty' "${state}")
  if [[ -n ${docid} ]]; then
    reply 200 "{\"count\": 1, \"results\": [{\"id\": ${docid}}]}"
  else
    reply 200 '{"count": 0, "results": []}'
  fi
  exit 0
fi

# the upload: the new document and its task; STUB_TASK_MODE picks the outcome
if [[ ${method} == POST && ${path} == api/documents/post_document/ ]]; then
  docid=$(jq '.nextid' "${state}")
  taskid=$((docid + 1))
  title="" created="" corr="" dtype="" tags="[]" cf="{}" sha=""
  for f in "${forms[@]}"; do
    name=${f%%=*}
    val=${f#*=}
    case ${name} in
    document) sha=$(sha256sum -- "${val#@}" | cut -d' ' -f1) ;;
    title) title=$(unquote "${val}") ;;
    created) created=${val} ;;
    correspondent) corr=${val} ;;
    document_type) dtype=${val} ;;
    tags) tags=$(jq -cn --argjson t "${val}" --argjson a "${tags}" '$a + [$t]') ;;
    custom_fields) cf=$(unquote "${val}") ;;
    esac
  done
  case ${STUB_TASK_MODE:-success} in
  success | complete)
    stw --argjson id "${docid}" --argjson task "${taskid}" --arg t "${title}" --arg c "${created}" \
      --argjson corr "${corr:-null}" --argjson dt "${dtype:-null}" --argjson tags "${tags}" \
      --argjson cf "$(jq -c 'to_entries | map({field: (.key | tonumber), value: .value})' <<<"${cf}")" \
      --arg s "${sha}" --arg st "${STUB_TASK_MODE:-success}" '
      .nextid += 2
      | .docs[($id | tostring)] = {id: $id, title: $t, created: $c, correspondent: $corr,
                                   document_type: $dt, tags: $tags, custom_fields: $cf}
      | .checksums[$s] = $id
      | .tasks[($task | tostring)] = {status: $st, related_document: $id}'
    ;;
  duplicate)
    stw --argjson task "${taskid}" --argjson dup "${STUB_DUP_DOC:?}" \
      '.nextid += 2 | .tasks[($task | tostring)] = {status: "failure", result_data: {duplicate_of: $dup}}'
    ;;
  failure)
    stw --argjson task "${taskid}" \
      '.nextid += 2 | .tasks[($task | tostring)] = {status: "failure", result_data: {error: "stub: injected failure"}}'
    ;;
  esac
  reply 200 "${taskid}"
  exit 0
fi

if [[ ${method} == GET && ${path} == api/tasks/ ]]; then
  reply 200 "{\"results\": [$(jq -c --arg t "$(qparam task_id)" '.tasks[$t] // {}' "${state}")]}"
  exit 0
fi

# one document: read, or patched the way Paperless does (both lists replaced)
if [[ ${path} =~ ^api/documents/([0-9]+)/$ ]]; then
  did=${BASH_REMATCH[1]}
  if [[ ${method} == PATCH ]]; then
    stw --arg d "${did}" --argjson p "${data}" '.docs[$d].tags = $p.tags | .docs[$d].custom_fields = $p.custom_fields'
    reply 200 "$(jq -c --arg d "${did}" '.docs[$d]' "${state}")"
    exit 0
  fi
  if [[ ${method} == GET ]]; then
    body=$(jq -c --arg d "${did}" '.docs[$d] // empty' "${state}")
    if [[ -n ${body} ]]; then
      reply 200 "${body}"
    else
      reply 404 '{"detail": "stub: no such document"}'
    fi
    exit 0
  fi
fi
reply 404 '{"detail": "stub: no route"}'
exit 0
STUB
chmod +x "${stub}/bin/curl"
bash_bin=$(command -v bash)
sed -i "1s|.*|#!${bash_bin}|" "${stub}/bin/curl"

# --- helpers ----------------------------------------------------------------
rc=0
out=""
# run [VAR=value ...] -- <script arguments...>: the REAL script with the stub
# curl first on PATH; stdout in $out, stderr in $err, the exit status in $rc.
run() {
  local -a envs=()
  while [[ "$1" != -- ]]; do
    envs+=("$1")
    shift
  done
  shift
  rc=0
  out=$(env PATH="${stub}/bin:${PATH}" STUB_LOG="${log}" STUB_STATE="${stub_state}" \
    ${envs[@]+"${envs[@]}"} bash "${SCRIPT}" "$@" 2>"${err}") || rc=$?
}
reset_log() { : >"${log}"; }
n_calls() { grep -c '^INV #' "${log}" || true; }
calls() { grep -cF -- "METHOD $1 $2" "${log}" || true; }
# inv_calls <text>: numbers of the invocations whose block contains the text
inv_calls() {
  awk -v pat="$1" '
    /^INV #[0-9]+ BEGIN$/ { n = substr($2, 2); hit = 0; next }
    index($0, pat) > 0 { hit = 1 }
    /^INV END$/ { if (hit) print n }
  ' "${log}"
}
inv_block() { # <number>: the logged lines of one invocation
  awk -v want="#$1" '
    /^INV #[0-9]+ BEGIN$/ { on = ($2 == want) }
    on { print }
    /^INV END$/ { on = 0 }
  ' "${log}"
}
block_of() { # <text>: the first invocation whose block contains the text
  local nums first
  nums=$(inv_calls "$1")
  first=$(sed -n 1p <<<"${nums}")
  inv_block "${first}"
}
body_of() { # <document id>: the JSON body of the first PATCH to the document
  local blk
  blk=$(block_of "METHOD PATCH ${API}/api/documents/$1/")
  sed -n 's/^BODY //p' <<<"${blk}"
}
docid_of() { sed -nE "s/^UPLOAD ${1} doc=([0-9]+) .*/\1/p" <<<"${out}"; }
name_id() { jq -r --arg e "$1" --arg n "$2" '(.names[$e] // [])[] | select(.name == $n) | .id' "${stub_state}"; }
# seed <names json> <docs json> <checksums json>: a fresh stub state
seed() {
  jq -n --argjson names "$1" --argjson docs "$2" --argjson cks "$3" \
    '{nextid: 1000, names: $names, docs: $docs, tasks: {}, checksums: $cks}' >"${stub_state}"
}
fx() { # <tree> <relpath> <content> [mtime]: one fixture file
  mkdir -p "$1/$(dirname "$2")"
  printf '%s' "$3" >"$1/$2"
  if [[ -n "${4:-}" ]]; then touch -d "$4" "$1/$2"; fi
}
row() { # <columns...>: one TSV line
  local IFS=$'\t'
  printf '%s\n' "$*"
}
sha_of() { sha256sum -- "$1" | cut -d' ' -f1; }
tree_digest() { find "$1" -type f -exec sha256sum -- {} + | LC_ALL=C sort; }

API=http://127.0.0.1:1
COMMON=(--url "${API}" --token-file "${token}")
NAMES_BASE='{"tags":[{"id":10,"name":"google-drive"}],"correspondents":[{"id":2,"name":"Café Süd GmbH"}],"document_types":[{"id":1,"name":"Receipt"},{"id":2,"name":"Invoice"},{"id":3,"name":"Bank Statement"}],"custom_fields":[]}'
NAMES_FULL='{"tags":[{"id":10,"name":"google-drive"},{"id":11,"name":"Docs"},{"id":13,"name":"amex"},{"id":14,"name":"bank-sync"}],"correspondents":[],"document_types":[],"custom_fields":[{"id":3,"name":"source_path"},{"id":4,"name":"bank_sync_receipt"}]}'

# --- the fixture tree -------------------------------------------------------
PDF='2024-03-05 Rechnung Café Süd GmbH.pdf'
PDF_TITLE='Rechnung 2024-000117 – Café Süd'
JPG='scan, 0001.jpg'
tree="${scratch}/tree"
fx "${tree}" "Archive/b.txt" 'same bytes in two folders' '2024-11-20 10:00'
fx "${tree}" "Notes/a.txt" 'same bytes in two folders' '2024-11-20 10:00'
fx "${tree}" "Branding/letterhead.png" 'png bytes' '2024-06-01 10:00'
fx "${tree}" "Finance/${PDF}" '%PDF-1.4 rechnung'
fx "${tree}" "Notes/index.tsv" 'a	b'
fx "${tree}" "Photos/${JPG}" 'jpeg bytes' '2024-07-15 10:00'
fx "${tree}" "Voice/memo.wav" 'RIFF bytes'
fx "${tree}" "__MACOSX/._x.pdf" 'macos junk'
fx "${tree}" "certs/client.pfx" 'key material'
meta="${scratch}/meta.tsv"
{
  row path sha256 kind doc_date issuer recipient amount currency invoice_no title notes entity source_tag
  # a row whose entity column is empty: no entity tag, although the file sits in a folder
  row "Archive/b.txt" "" text "" "Nord Handel GmbH" "" "" "" "" "Notizen Nord" "" "" ""
  # a non-ASCII title and issuer, the entity named by the row and not by the folder
  row "Finance/${PDF}" "" invoice 2024-03-05 "Café Süd GmbH" "" 88.50 EUR RE-2024-000117 "${PDF_TITLE}" "" "Rechnungen" ""
} >"${meta}"
sha_txt=$(sha_of "${tree}/Archive/b.txt")
sha_png=$(sha_of "${tree}/Branding/letterhead.png")
sha_pdf=$(sha_of "${tree}/Finance/${PDF}")
sha_tsv=$(sha_of "${tree}/Notes/index.tsv")
sha_jpg=$(sha_of "${tree}/Photos/${JPG}")
sha_wav=$(sha_of "${tree}/Voice/memo.wav")
sha_mac=$(sha_of "${tree}/__MACOSX/._x.pdf")
sha_pfx=$(sha_of "${tree}/certs/client.pfx")

echo "== leg 1: dry run over the fixture tree =="
before=$(tree_digest "${tree}")
state1="${scratch}/state-dry.tsv"
reset_log
run -- --dry-run --root "${tree}" --metadata "${meta}" --state "${state1}" --asset-dirs Branding "${COMMON[@]}"
eq "leg1: exit status" "${rc}" 0
eqc "leg1: the listing and the hashes of the tree are unchanged" "${before}" tree_digest "${tree}"
check "leg1: the state file is not written" test ! -e "${state1}"
eqc "leg1: Paperless is not contacted" 0 n_calls
has "leg1: the pdf takes its row: title, noon winter time, type, issuer, entity tag, path" \
  "UPLOAD ${sha_pdf:0:12} doc=- ${PDF_TITLE} | created=2024-03-05T12:00:00+01:00 type=Invoice correspondent=Café Süd GmbH tags=google-drive,Rechnungen source_path=Finance/${PDF}" "${out}"
lacks "leg1: the folder is no entity tag when the row names one" "tags=google-drive,Finance" "${out}"
has "leg1: the jpg without a row takes its stem, its mtime (summer time) and its folder" \
  "UPLOAD ${sha_jpg:0:12} doc=- scan, 0001 | created=2024-07-15T12:00:00+02:00 type=- correspondent=- tags=google-drive,Photos source_path=Photos/${JPG}" "${out}"
has "leg1: the first twin is uploaded with both paths joined by ' ; '" \
  "UPLOAD ${sha_txt:0:12} doc=- Notizen Nord | created=2024-11-20T12:00:00+01:00 type=- correspondent=Nord Handel GmbH tags=google-drive source_path=Archive/b.txt ; Notes/a.txt" "${out}"
has "leg1: the second twin is the same document" \
  "EXISTS ${sha_txt:0:12} doc=- a | created=2024-11-20T12:00:00+01:00 type=- correspondent=- tags=google-drive,Notes source_path=Archive/b.txt ; Notes/a.txt" "${out}"
has "leg1: the pfx is a secret" "SKIP-secret ${sha_pfx:0:12} certs/client.pfx" "${out}"
eqc "leg1: the secret is named once, as skipped" 1 count 'client.pfx' "${out}"
has "leg1: the wav is media" "SKIP-media ${sha_wav:0:12} Voice/memo.wav" "${out}"
has "leg1: the __MACOSX file is junk" "SKIP-junk ${sha_mac:0:12} __MACOSX/._x.pdf" "${out}"
has "leg1: the tsv is SKIP-other, named with its extension" "SKIP-other ${sha_tsv:0:12} Notes/index.tsv (tsv)" "${out}"
has "leg1: the png under a folder of --asset-dirs is an asset" "SKIP-asset ${sha_png:0:12} Branding/letterhead.png" "${out}"
eqc "leg1: three UPLOAD lines" 3 count_re '^UPLOAD ' "${out}"
has "leg1: summary counts" \
  "# files=9 planned=9 document=4 upload=3 exists=1 duplicate=0 tagged=0 converged=0 skip-limit=0 failed=0" "${out}"
has "leg1: skip counts" \
  "# skip: junk=1 secret=1 media=1 web-source=0 asset=1 container=0 bank-data=0 other=1 (tsv=1) unreadable=0 skipped=0" "${out}"
has_in "leg1: the dry run says so" "dry-run complete (no Paperless, state or database writes)" "${err}"
lacks "leg1: the token is not in the output" "stubtoken" "${out}"
# negative: without --asset-dirs the image is a document
run -- --dry-run --root "${tree}" --metadata "${meta}" --state "${state1}" "${COMMON[@]}"
eq "leg1b: exit status" "${rc}" 0
has "leg1b: without --asset-dirs the png is a document" \
  "UPLOAD ${sha_png:0:12} doc=- letterhead | created=2024-06-01T12:00:00+02:00 type=- correspondent=- tags=google-drive,Branding source_path=Branding/letterhead.png" "${out}"
has "leg1b: nothing is an asset then" "asset=0 container=0 bank-data=0 other=1 (tsv=1)" "${out}"
eqc "leg1b: four UPLOAD lines" 4 count_re '^UPLOAD ' "${out}"
eqc "leg1b: the tree is still unchanged" "${before}" tree_digest "${tree}"
# negative: a metadata row with kind "skip" keeps a document out of the archive
meta_skip="${scratch}/meta-skip.tsv"
{
  row path sha256 kind doc_date issuer recipient amount currency invoice_no title notes entity source_tag
  row "Photos/${JPG}" "" skip "" "" "" "" "" "" "" "" "" ""
} >"${meta_skip}"
run -- --dry-run --root "${tree}" --metadata "${meta_skip}" --state "${state1}" --asset-dirs Branding "${COMMON[@]}"
eq "leg1c: exit status" "${rc}" 0
has "leg1c: a row of kind skip keeps the file out" "SKIP-skipped ${sha_jpg:0:12} Photos/${JPG}" "${out}"
lacks "leg1c: the skipped file is not uploaded" "UPLOAD ${sha_jpg:0:12}" "${out}"
has "leg1c: the summary counts the class" "unreadable=0 skipped=1" "${out}"

echo "== leg 2: write run against the stub =="
state2="${scratch}/state-write.tsv"
seed "${NAMES_BASE}" '{}' '{}'
reset_log
run -- --root "${tree}" --metadata "${meta}" --state "${state2}" --asset-dirs Branding "${COMMON[@]}"
eq "leg2: exit status" "${rc}" 0
has "leg2: summary counts" \
  "# files=9 planned=9 document=4 upload=3 exists=1 duplicate=0 tagged=0 converged=0 skip-limit=0 failed=0" "${out}"
id_txt=$(docid_of "${sha_txt:0:12}")
id_pdf=$(docid_of "${sha_pdf:0:12}")
id_jpg=$(docid_of "${sha_jpg:0:12}")
check "leg2: every upload names its new document id" test -n "${id_txt}" -a -n "${id_pdf}" -a -n "${id_jpg}"
check "leg2: the three ids differ" test "${id_txt}" != "${id_pdf}" -a "${id_pdf}" != "${id_jpg}"
has "leg2: the pdf line" \
  "UPLOAD ${sha_pdf:0:12} doc=${id_pdf} ${PDF_TITLE} | created=2024-03-05T12:00:00+01:00 type=Invoice correspondent=Café Süd GmbH tags=google-drive,Rechnungen source_path=Finance/${PDF}" "${out}"
has "leg2: an issuer that does not exist is no correspondent" \
  "UPLOAD ${sha_txt:0:12} doc=${id_txt} Notizen Nord | created=2024-11-20T12:00:00+01:00 type=- correspondent=- tags=google-drive source_path=Archive/b.txt ; Notes/a.txt" "${out}"
has "leg2: the twin is EXISTS with the same id" "EXISTS ${sha_txt:0:12} doc=${id_txt} a |" "${out}"
eqc "leg2: the state file holds one row per checksum" 3 lines "${state2}"
has_in "leg2: the pdf's row: sha256, document id, uploaded" "${sha_pdf}	${id_pdf}	uploaded" "${state2}"
has_in "leg2: the jpg's row" "${sha_jpg}	${id_jpg}	uploaded" "${state2}"
eqc "leg2: a checksum lookup precedes every upload" 3 calls GET "${API}/api/documents/?checksum__iexact="
# the pdf's form
block=$(block_of "SHA ${sha_pdf}")
has "leg2: the pdf's file is posted" "FORM document=@${tree}/Finance/${PDF}" "${block}"
has "leg2: title from the row, non-ASCII letters intact" "FORM title=${PDF_TITLE}" "${block}"
has "leg2: created at noon, winter offset" "FORM created=2024-03-05T12:00:00+01:00" "${block}"
has "leg2: the existing correspondent by id" "FORM correspondent=2" "${block}"
has "leg2: the Invoice type by id" "FORM document_type=2" "${block}"
has "leg2: the source tag id" "FORM tags=10" "${block}"
id_rechnungen=$(name_id tags Rechnungen)
id_photos=$(name_id tags Photos)
id_sp=$(name_id custom_fields source_path)
has "leg2: the entity tag id" "FORM tags=${id_rechnungen}" "${block}"
eqc "leg2: exactly two tags on the pdf" 2 count 'FORM tags=' "${block}"
cf=$(sed -n 's/^FORM custom_fields=//p' <<<"${block}")
check "leg2: custom_fields is JSON and names source_path with the relative path" \
  jq -e --arg f "${id_sp}" --arg p "Finance/${PDF}" '.[$f] == $p and (keys | length) == 1' <<<"${cf}"
# the jpg's form: a comma in the name goes through a sanitized link
block=$(block_of "SHA ${sha_jpg}")
matches "leg2: a comma in the file name goes through a sanitized link" 'FORM document=@.*/scan_ 0001\.jpg$' "${block}"
has "leg2: the posted bytes are the fixture's" "SHA ${sha_jpg}" "${block}"
has "leg2: title from the stem, underscore and comma kept as they read" "FORM title=scan, 0001" "${block}"
has "leg2: created from the mtime, summer offset" "FORM created=2024-07-15T12:00:00+02:00" "${block}"
lacks "leg2: no correspondent field without an issuer" "FORM correspondent=" "${block}"
lacks "leg2: no document type field for kind other" "FORM document_type=" "${block}"
has "leg2: the folder tag id" "FORM tags=${id_photos}" "${block}"
# the txt's form
block=$(block_of "SHA ${sha_txt}")
cf=$(sed -n 's/^FORM custom_fields=//p' <<<"${block}")
check "leg2: source_path joins both paths of the byte-identical twins with ' ; '" \
  jq -e --arg f "${id_sp}" --arg p "Archive/b.txt ; Notes/a.txt" '.[$f] == $p' <<<"${cf}"
has "leg2: title from the row" "FORM title=Notizen Nord" "${block}"
lacks "leg2: an unknown issuer is not sent as correspondent" "FORM correspondent=" "${block}"
lacks "leg2: kind text has no document type" "FORM document_type=" "${block}"
eqc "leg2: exactly one tag on the txt (the row's empty entity adds none)" 1 count 'FORM tags=' "${block}"
# what the stub was asked to create
has_in "leg2: source_path is created as longtext" 'BODY {"name":"source_path","data_type":"longtext"}' "${log}"
has_in "leg2: a tag is created with algorithm 0 and no inbox flag" 'BODY {"name":"Rechnungen","matching_algorithm":0,"is_inbox_tag":false}' "${log}"
eqc "leg2: two tags were created" 2 calls POST "${API}/api/tags/"
eqc "leg2: no correspondent is ever created" 0 calls POST "${API}/api/correspondents/"
eqc "leg2: no document type is ever created" 0 calls POST "${API}/api/document_types/"
eqc "leg2: three upload calls" 3 calls POST "${API}/api/documents/post_document/"
eqc "leg2: three task polls" 3 calls GET "${API}/api/tasks/"
eqc "leg2: no PATCH in the archive pass" 0 calls PATCH "${API}/api/documents/"
n_all=$(n_calls)
eqc "leg2: every call carried the token header (${n_all} calls)" "${n_all}" count_in 'auth-ok' "${log}"
eqc "leg2: no call without it" 0 count_in 'auth-missing' "${log}"
lacks_in "leg2: the token value is in no logged argv" "stubtoken" "${log}"
lacks "leg2: the token never reaches stdout" "stubtoken" "${out}"
lacks_in "leg2: the token never reaches stderr" "stubtoken" "${err}"
# the second run is converged
reset_log
run -- --root "${tree}" --metadata "${meta}" --state "${state2}" --asset-dirs Branding "${COMMON[@]}"
eq "leg2b: exit status" "${rc}" 0
eqc "leg2b: every document line is EXISTS" 4 count_re '^EXISTS ' "${out}"
eqc "leg2b: no UPLOAD line" 0 count_re '^UPLOAD ' "${out}"
eqc "leg2b: no upload call" 0 calls POST "${API}/api/documents/post_document/"
eqc "leg2b: not one call at all" 0 n_calls
has "leg2b: summary counts" "upload=0 exists=4 duplicate=0 tagged=0 converged=0 skip-limit=0 failed=0" "${out}"
eqc "leg2b: the state file did not grow" 3 lines "${state2}"
# the fallback: a lost state file is rebuilt from the checksum filter, nothing is uploaded twice
reset_log
run -- --root "${tree}" --metadata "${meta}" --state "${scratch}/state-write-again.tsv" --asset-dirs Branding "${COMMON[@]}"
eq "leg2c: exit status" "${rc}" 0
eqc "leg2c: every document line is EXISTS" 4 count_re '^EXISTS ' "${out}"
eqc "leg2c: nothing is uploaded twice" 0 calls POST "${API}/api/documents/post_document/"
eqc "leg2c: one checksum lookup per unknown checksum" 3 calls GET "${API}/api/documents/?checksum__iexact="
eqc "leg2c: the rebuilt state has the three rows, all existing" 3 count_in $'\texisting' "${scratch}/state-write-again.tsv"

echo "== leg 3: task duplicate and task failure =="
min="${scratch}/min"
fx "${min}" "one.pdf" '%PDF-1.4 one'
sha_one=$(sha_of "${min}/one.pdf")
state3="${scratch}/state-dup.tsv"
seed "${NAMES_BASE}" '{}' '{}'
reset_log
run STUB_TASK_MODE=duplicate STUB_DUP_DOC=777 -- --root "${min}" --state "${state3}" "${COMMON[@]}"
eq "leg3: a duplicate is not a failure" "${rc}" 0
has "leg3: DUPLICATE names the document Paperless already holds" "DUPLICATE ${sha_one:0:12} doc=777 one | created=" "${out}"
has_in "leg3: the state row says existing" "${sha_one}	777	existing" "${state3}"
has "leg3: the summary counts it" "upload=0 exists=0 duplicate=1 tagged=0 converged=0 skip-limit=0 failed=0" "${out}"
eqc "leg3: no FAILED line" 0 count_re '^FAILED ' "${out}"
eqc "leg3: the task was polled once" 1 calls GET "${API}/api/tasks/"
reset_log
run -- --root "${min}" --state "${state3}" "${COMMON[@]}"
eq "leg3b: exit status" "${rc}" 0
has "leg3b: the next run reports EXISTS, no retry" "EXISTS ${sha_one:0:12} doc=777 one |" "${out}"
eqc "leg3b: no second upload" 0 calls POST "${API}/api/documents/post_document/"
eqc "leg3b: one state row only" 1 lines "${state3}"
state3b="${scratch}/state-fail.tsv"
seed "${NAMES_BASE}" '{}' '{}'
reset_log
run STUB_TASK_MODE=failure -- --root "${min}" --state "${state3b}" "${COMMON[@]}"
eq "leg3c: any other task failure exits 2" "${rc}" 2
has "leg3c: the FAILED line" "FAILED ${sha_one:0:12} doc=- one | created=" "${out}"
has "leg3c: the summary counts it" "upload=0 exists=0 duplicate=0 tagged=0 converged=0 skip-limit=0 failed=1" "${out}"
has "leg3c: the failed item is listed" '#   one.pdf: upload failed (task failed: {"error":"stub: injected failure"})' "${out}"
check "leg3c: no state row for a failed upload" test ! -e "${state3b}"
eqc "leg3c: no document exists in the stub" 0 jq '.docs | length' "${stub_state}"

echo "== leg 4: --tag-existing patches additively =="
tagt="${scratch}/tagt"
fx "${tagt}" "Docs/one.pdf" '%PDF-1.4 one'
sha_tag=$(sha_of "${tagt}/Docs/one.pdf")
state4="${scratch}/state-tag.tsv"
row sha256 document_id origin >"${state4}"
row "${sha_tag}" 770 uploaded >>"${state4}"
seed "${NAMES_FULL}" '{"770": {"id": 770, "title": "one", "created": "2024-01-01T12:00:00+01:00", "correspondent": null,
  "document_type": null, "tags": [1, 2], "custom_fields": [{"field": 7, "value": "keep-a"}, {"field": 8, "value": "keep-b"}]}}' '{}'
reset_log
run -- --root "${tagt}" --state "${state4}" --tag-existing "${COMMON[@]}"
eq "leg4: exit status" "${rc}" 0
has "leg4: the EXISTS line" "EXISTS ${sha_tag:0:12} doc=770 one | created=" "${out}"
has "leg4: the summary counts the patch" "upload=0 exists=1 duplicate=0 tagged=1 converged=0 skip-limit=0 failed=0" "${out}"
eqc "leg4: the document is read once before the patch" 1 calls GET "${API}/api/documents/770/?truncate_content=true"
eqc "leg4: exactly one PATCH" 1 calls PATCH "${API}/api/documents/770/"
body=$(body_of 770)
check "leg4: tags are existing plus planned" jq -e '.tags == [1, 2, 10, 11]' <<<"${body}"
check "leg4: both existing custom fields are kept and source_path is added" \
  jq -e '.custom_fields == [{"field": 3, "value": "Docs/one.pdf"}, {"field": 7, "value": "keep-a"}, {"field": 8, "value": "keep-b"}]' <<<"${body}"
check "leg4: the body carries none of title, created, correspondent, document_type" \
  jq -e '(has("title") or has("created") or has("correspondent") or has("document_type")) | not' <<<"${body}"
eqc "leg4: the state file did not grow" 2 lines "${state4}"
reset_log
run -- --root "${tagt}" --state "${state4}" --tag-existing "${COMMON[@]}"
eq "leg4b: exit status" "${rc}" 0
has "leg4b: the second run is converged" "upload=0 exists=1 duplicate=0 tagged=0 converged=1 skip-limit=0 failed=0" "${out}"
eqc "leg4b: the second run sends no PATCH" 0 calls PATCH "${API}/api/documents/"

echo "== leg 5: --link =="
linkt="${scratch}/linkt"
fx "${linkt}" "Amex/2024-03-08 Beleg.pdf" 'pdf amex'
fx "${linkt}" "Receipts/2024-01-15 Alt.pdf" 'pdf alt'
fx "${linkt}" "Receipts/2024-03-02 Nord Handel.pdf" 'pdf reference'
fx "${linkt}" "Receipts/2024-03-04 Beleg kurz.pdf" 'pdf kurz'
fx "${linkt}" "Receipts/2024-03-04 Beleg lang.pdf" 'pdf lang'
fx "${linkt}" "Receipts/2024-03-05 Essen.pdf" 'pdf essen'
fx "${linkt}" "Receipts/2024-03-05 Kassenbon.pdf" 'pdf kassenbon'
fx "${linkt}" "Wise/transfer__44771122__receipt.pdf" 'pdf wise'
sha_amex=$(sha_of "${linkt}/Amex/2024-03-08 Beleg.pdf")
sha_alt=$(sha_of "${linkt}/Receipts/2024-01-15 Alt.pdf")
sha_ref=$(sha_of "${linkt}/Receipts/2024-03-02 Nord Handel.pdf")
sha_kurz=$(sha_of "${linkt}/Receipts/2024-03-04 Beleg kurz.pdf")
sha_lang=$(sha_of "${linkt}/Receipts/2024-03-04 Beleg lang.pdf")
sha_essen=$(sha_of "${linkt}/Receipts/2024-03-05 Essen.pdf")
sha_bon=$(sha_of "${linkt}/Receipts/2024-03-05 Kassenbon.pdf")
sha_wise=$(sha_of "${linkt}/Wise/transfer__44771122__receipt.pdf")
meta5="${scratch}/meta-link.tsv"
{
  row path sha256 kind doc_date issuer recipient amount currency invoice_no title notes entity source_tag
  row "Amex/2024-03-08 Beleg.pdf" "" receipt 2024-03-08 "" "" 7.50 EUR "" "" "" "" ""
  row "Receipts/2024-01-15 Alt.pdf" "" receipt 2024-01-15 "" "" 20.00 EUR "" "" "" "" ""
  row "Receipts/2024-03-02 Nord Handel.pdf" "" receipt 2024-03-02 "Nord Handel GmbH" "" 88.50 EUR RE-2024-000117 "" "" "" ""
  row "Receipts/2024-03-04 Beleg kurz.pdf" "" receipt 2024-03-04 "" "" "" EUR 3987 "" "" "" ""
  # 9398772234 is only part of the transaction's word 149398772234: not a whole word, no link
  row "Receipts/2024-03-04 Beleg lang.pdf" "" receipt 2024-03-04 "" "" "" EUR 9398772234 "" "" "" ""
  row "Receipts/2024-03-05 Essen.pdf" "" receipt 2024-03-05 "Gamma Shop" "" 50.00 EUR "" "" "" "" ""
  row "Receipts/2024-03-05 Kassenbon.pdf" "" receipt 2024-03-05 "" "" 19.99 EUR "" "" "" "" ""
  row "Wise/transfer__44771122__receipt.pdf" "" receipt 2024-03-06 "" "" 12.00 EUR "" "" "" "" ""
} >"${meta5}"
tx="${scratch}/tx.tsv"
{
  row id provider balance_id amount_value amount_currency total_amount_value type status description reference merchant_name date related_transaction_id
  row bank-tx-1 bank chk-1 -8850 EUR -8850 transfer booked "Lastschrift RE-2024-000117 Nord Handel" "" "" 2024-03-02T10:00:00+01:00 ""
  row bank-tx-2 bank chk-1 -1999 EUR -1999 card booked "KAFFEE BAR Muenchen" "" "" 2024-03-07T10:00:00+01:00 ""
  row bank-tx-2b bank chk-1 -1999 EUR -1999 card booked "Spaetkauf" "" "" 2024-03-20T10:00:00+01:00 ""
  row FEE-1999 bank chk-1 -1999 EUR -1999 fee booked "Gebuehr" "" "" 2024-03-06T10:00:00+01:00 ""
  row bank-tx-3 bank chk-1 -5000 EUR -5000 card booked "Payee Alpha" "" "" 2024-03-05T10:00:00+01:00 ""
  row bank-tx-4 bank chk-1 -5000 EUR -5000 card booked "Payee Beta" "" "" 2024-03-06T10:00:00+01:00 ""
  row bank-tx-7 bank chk-1 -777 EUR -777 transfer booked "Uebertrag alt" "" "" 2024-01-15T10:00:00+01:00 ""
  row transfer-44771122 Wise W-777 -1200 EUR -1200 transfer booked "Karte an jemanden" "" "" 2024-03-06T10:00:00+01:00 ""
  # 3987 is inside 93987722 and 9398772234 inside 149398772234: not whole words there.
  # bank-tx-11 holds 3987 as a whole word: too short an invoice number to count as evidence.
  row bank-tx-9 bank chk-1 -100 EUR -100 card booked "Karte 93987722" "" "" 2024-03-04T10:00:00+01:00 ""
  row bank-tx-10 bank chk-1 -100 EUR -100 card booked "Karte 149398772234" "" "" 2024-03-04T10:00:00+01:00 ""
  row bank-tx-11 bank chk-1 -100 EUR -100 card booked "Vorfall 3987" "" "" 2024-03-04T10:00:00+01:00 ""
} >"${tx}"
state5="${scratch}/state-link.tsv"
row sha256 document_id origin >"${state5}"
docs5=$(jq -Rn '[inputs | split("\t") | {key: .[0], value: {id: (.[0] | tonumber), title: .[1], created: "2024-03-05T12:00:00+01:00",
  correspondent: null, document_type: 1, tags: (.[2] | split(",") | map(tonumber)), custom_fields: (.[3] | fromjson)}}] | from_entries' <<EOF
515	2024-03-08 Beleg	10,13	[]
516	2024-01-15 Alt	10	[{"field":4,"value":"bank/receipt/bank-tx-7"}]
510	2024-03-02 Nord Handel	10	[]
511	2024-03-04 Beleg kurz	10	[]
512	2024-03-04 Beleg lang	10	[]
514	2024-03-05 Essen	10	[]
513	2024-03-05 Kassenbon	10	[]
517	transfer__44771122__receipt	10	[]
EOF
)
{
  row "${sha_amex}" 515 uploaded
  row "${sha_alt}" 516 uploaded
  row "${sha_ref}" 510 uploaded
  row "${sha_kurz}" 511 uploaded
  row "${sha_lang}" 512 uploaded
  row "${sha_essen}" 514 uploaded
  row "${sha_bon}" 513 uploaded
  row "${sha_wise}" 517 uploaded
} >>"${state5}"
seed "${NAMES_FULL}" "${docs5}" '{}'
links="${scratch}/links.tsv"
unmatched="${scratch}/unmatched.tsv"
reset_log
run -- --root "${linkt}" --metadata "${meta5}" --state "${state5}" --link --tx "${tx}" \
  --links-out "${links}" --unmatched-out "${unmatched}" --bank-sync-url https://dashboard.example "${COMMON[@]}"
eq "leg5: exit status" "${rc}" 0
has_in "leg5: the fee row is left out of the matching" "(1 fee, balance, direct-debit and bank-detail rows left out" "${err}"
has_in "leg5: every other transaction row takes part" "transactions: 10 rows from " "${err}"
has "leg5: linked by reference" "LINK how=reference ${sha_ref:0:12} doc=510 bank/receipt/bank-tx-1 2024-03-02 Nord Handel" "${out}"
has "leg5: linked by anchored-id, the Wise id without transfer-" "LINK how=anchored-id ${sha_wise:0:12} doc=517 Wise/receipt/44771122 transfer 44771122 receipt" "${out}"
lacks "leg5: the Wise reference id is never the raw row id" "Wise/receipt/transfer-" "${out}"
has "leg5: linked by amount+date (the FEE- row and the one outside the window do not count)" "LINK how=amount+date ${sha_bon:0:12} doc=513 bank/receipt/bank-tx-2 2024-03-05 Kassenbon" "${out}"
has "leg5: ambiguous(2): two candidates, none named by the issuer" "UNMATCHED reason=ambiguous(2) ${sha_essen:0:12} doc=514 2024-03-05 Essen" "${out}"
has "leg5: 3987 does not link a transaction holding it inside 93987722, nor one holding it as a word" "UNMATCHED reason=no-amount ${sha_kurz:0:12} doc=511 2024-03-04 Beleg kurz" "${out}"
has "leg5: a long invoice number inside a longer word is not a whole word" "UNMATCHED reason=no-amount ${sha_lang:0:12} doc=512 2024-03-04 Beleg lang" "${out}"
lacks "leg5: neither short nor embedded invoice number links" "how=reference ${sha_kurz:0:12}" "${out}"
lacks "leg5: the embedded long number does not link either" "how=reference ${sha_lang:0:12}" "${out}"
has "leg5: already linked: reported with the key it carries" "ALREADY-LINKED ${sha_alt:0:12} doc=516 2024-01-15 Alt" "${out}"
has "leg5: the amex receipt has no candidate" "UNMATCHED reason=no-candidate ${sha_amex:0:12} doc=515 2024-03-08 Beleg" "${out}"
has "leg5: link summary" \
  "# links: linked=3 reference=1 reference+amount=0 anchored-id=1 amount+date=1 amount+date+name=0 already-linked=1 unmatched=4 no-amount=2 no-date=0 no-candidate=1 ambiguous=1" "${out}"
eqc "leg5: nothing was uploaded in the link run" 0 calls POST "${API}/api/documents/post_document/"
id_txurl=$(name_id custom_fields bank_sync_tx_url)
id_unmatched=$(name_id tags bank-sync-unmatched)
check "leg5: bank_sync_tx_url was created" test -n "${id_txurl}"
check "leg5: bank-sync-unmatched was created" test -n "${id_unmatched}"
has_in "leg5: the url field's create body" 'BODY {"name":"bank_sync_tx_url","data_type":"url"}' "${log}"
has_in "leg5: the unmatched tag's create body" 'BODY {"name":"bank-sync-unmatched","matching_algorithm":0,"is_inbox_tag":false}' "${log}"
body=$(body_of 510)
check "leg5: the reference link's PATCH: receipt key, tx url with tx, provider and balanceID, tag bank-sync" \
  jq -e --argjson t "${id_txurl}" --arg k "bank/receipt/bank-tx-1" --arg u "https://dashboard.example/transactions?tx=bank-tx-1&provider=bank&balanceID=chk-1" \
  '(.tags | index(14)) != null and .custom_fields == [{"field": 4, "value": $k}, {"field": $t, "value": $u}]' <<<"${body}"
body=$(body_of 517)
check "leg5: the Wise link's PATCH uses the stripped id" \
  jq -e --argjson t "${id_txurl}" --arg k "Wise/receipt/44771122" --arg u "https://dashboard.example/transactions?tx=44771122&provider=Wise&balanceID=W-777" \
  '(.tags | index(14)) != null and .custom_fields == [{"field": 4, "value": $k}, {"field": $t, "value": $u}]' <<<"${body}"
body=$(body_of 513)
check "leg5: the amount+date link's PATCH" \
  jq -e --argjson t "${id_txurl}" --arg k "bank/receipt/bank-tx-2" --arg u "https://dashboard.example/transactions?tx=bank-tx-2&provider=bank&balanceID=chk-1" \
  '(.tags | index(14)) != null and .custom_fields == [{"field": 4, "value": $k}, {"field": $t, "value": $u}]' <<<"${body}"
for d in 511 512 514; do
  body=$(body_of "${d}")
  check "leg5: unmatched receipt ${d} gets bank-sync and bank-sync-unmatched, no custom field" \
    jq -e --argjson u "${id_unmatched}" '(.tags | index(14)) != null and (.tags | index($u)) != null and .custom_fields == []' <<<"${body}"
done
body=$(body_of 515)
check "leg5: the amex receipt keeps amex, gets bank-sync and NOT bank-sync-unmatched" \
  jq -e --argjson u "${id_unmatched}" '(.tags | index(13)) != null and (.tags | index(14)) != null and (.tags | index($u)) == null' <<<"${body}"
eqc "leg5: the already-linked document is never patched" 0 calls PATCH "${API}/api/documents/516/"
check "leg5: its receipt key is unchanged" jq -e '.docs["516"].custom_fields == [{"field": 4, "value": "bank/receipt/bank-tx-7"}]' "${stub_state}"
eqc "leg5: seven patches in all (three linked, four unmatched), none for the already-linked one" 7 calls PATCH "${API}/api/documents/"
eqc "leg5: links.tsv: header plus four rows" 5 lines "${links}"
has_in "leg5: links.tsv header" "sha256	document_id	provider	balance_id	reference_id	receipt_key	how	relpath" "${links}"
has_in "leg5: the reference row" "${sha_ref}	510	bank	chk-1	bank-tx-1	bank/receipt/bank-tx-1	reference	Receipts/2024-03-02 Nord Handel.pdf" "${links}"
has_in "leg5: the Wise row" "${sha_wise}	517	Wise	W-777	44771122	Wise/receipt/44771122	anchored-id	Wise/transfer__44771122__receipt.pdf" "${links}"
has_in "leg5: the already-linked row keeps its key" "${sha_alt}	516	bank	chk-1	bank-tx-7	bank/receipt/bank-tx-7	already-linked	Receipts/2024-01-15 Alt.pdf" "${links}"
eqc "leg5: unmatched.tsv: header plus four rows" 5 lines "${unmatched}"
has_in "leg5: the 3987 row" "${sha_kurz}	511	no-amount	2024-03-04		EUR	Receipts/2024-03-04 Beleg kurz.pdf" "${unmatched}"
has_in "leg5: the ambiguous row" "${sha_essen}	514	ambiguous(2)	2024-03-05	50.00	EUR	Receipts/2024-03-05 Essen.pdf" "${unmatched}"
eqc "leg5: the state file did not grow" 9 lines "${state5}"

echo "== leg 6: statement ledger =="
ledt="${scratch}/ledt"
fx "${ledt}" "Statements/2024-01.pdf" '%PDF-1.4 january'
fx "${ledt}" "Statements/2023-12.pdf" '%PDF-1.4 december'
sha_jan=$(sha_of "${ledt}/Statements/2024-01.pdf")
sha_dec=$(sha_of "${ledt}/Statements/2023-12.pdf")
meta6="${scratch}/meta-ledger.tsv"
{
  row path sha256 kind doc_date issuer recipient amount currency invoice_no title notes entity source_tag
  row "Statements/2024-01.pdf" "" statement 2024-01-31 "" "" "" EUR "" "" "" "" ""
  row "Statements/2023-12.pdf" "" statement 2023-12-31 "" "" "" EUR "" "" "" "" ""
} >"${meta6}"
ledger="${scratch}/ledger.tsv"
{
  row provider balance_id window_start window_end currency relpath
  row bank chk-1 2024-01-01 2024-01-31 EUR "Statements/2024-01.pdf"
  row bank chk-1 2023-12-01 2023-12-31 EUR "Statements/2023-12.pdf"
} >"${ledger}"
state6="${scratch}/state-ledger.tsv"
row sha256 document_id origin >"${state6}"
row "${sha_dec}" 820 existing >>"${state6}"
seed "${NAMES_FULL}" '{"820": {"id": 820, "title": "2023-12", "created": "2023-12-31T12:00:00+01:00", "correspondent": null,
  "document_type": 3, "tags": [10], "custom_fields": []}}' '{}'
db="${scratch}/bank-sync.db"
sqlite3 "${db}" 'CREATE TABLE paperless_uploads (
  id INTEGER PRIMARY KEY,
  provider TEXT NOT NULL, balance_id TEXT NOT NULL,
  window_start TEXT NOT NULL, window_end TEXT NOT NULL, currency TEXT NOT NULL,
  checksum TEXT NOT NULL, document_id INTEGER NOT NULL, duplicate INTEGER NOT NULL DEFAULT 0,
  filename TEXT NOT NULL, uploaded_at TEXT NOT NULL,
  UNIQUE (provider, balance_id, window_start, checksum));'
reset_log
run STUB_TASK_MODE=complete -- --root "${ledt}" --metadata "${meta6}" --state "${state6}" \
  --statement-ledger "${ledger}" --db "${db}" "${COMMON[@]}"
eq "leg6: exit status (a complete task counts as success)" "${rc}" 0
id_jan=$(docid_of "${sha_jan:0:12}")
check "leg6: the January statement was uploaded" test -n "${id_jan}"
has "leg6: its LEDGER line" "LEDGER ${sha_jan:0:12} doc=${id_jan} bank/chk-1/2024-01 Statements/2024-01.pdf" "${out}"
has "leg6: the LEDGER line of the statement that existed before" "LEDGER ${sha_dec:0:12} doc=820 bank/chk-1/2023-12 Statements/2023-12.pdf" "${out}"
has "leg6: summary" "upload=1 exists=1 duplicate=0 tagged=0 converged=0 skip-limit=0 failed=0" "${out}"
has "leg6: ledger summary" "# ledger: rows=2 missing=0" "${out}"
id_stmt=$(name_id custom_fields bank_sync_statement)
check "leg6: bank_sync_statement was created" test -n "${id_stmt}"
body=$(body_of "${id_jan}")
check "leg6: the uploaded statement is patched additively: tag bank-sync, source_path kept, the month field added" \
  jq -e --argjson f "${id_stmt}" --arg v "bank/chk-1/2024-01" \
  '(.tags | index(14)) != null and .custom_fields == [{"field": 3, "value": "Statements/2024-01.pdf"}, {"field": $f, "value": $v}]' <<<"${body}"
body=$(body_of 820)
check "leg6: the older statement gets its own month" \
  jq -e --argjson f "${id_stmt}" --arg v "bank/chk-1/2023-12" '(.tags | index(14)) != null and .custom_fields == [{"field": $f, "value": $v}]' <<<"${body}"
rows="${scratch}/ledger-rows.tsv"
sqlite3 -batch -separator '	' "${db}" "SELECT provider, balance_id, window_start, window_end, currency, checksum, document_id, duplicate, filename FROM paperless_uploads ORDER BY window_start" >"${rows}"
eqc "leg6: two ledger rows" 2 lines "${rows}"
has_in "leg6: the statement uploaded in this run is duplicate 0" \
  "bank	chk-1	2024-01-01 00:00:00+00:00	2024-01-31 00:00:00+00:00	EUR	${sha_jan}	${id_jan}	0	2024-01.pdf" "${rows}"
has_in "leg6: the statement that existed before is duplicate 1" \
  "bank	chk-1	2023-12-01 00:00:00+00:00	2023-12-31 00:00:00+00:00	EUR	${sha_dec}	820	1	2023-12.pdf" "${rows}"
stamps="${scratch}/uploaded_at.txt"
sqlite3 -batch "${db}" 'SELECT uploaded_at FROM paperless_uploads' >"${stamps}"
eqc "leg6: uploaded_at is a UTC timestamp" 2 count_re_in '^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}:[0-9]{2}\+00:00$' "${stamps}"
# the second identical run inserts nothing
reset_log
run -- --root "${ledt}" --metadata "${meta6}" --state "${state6}" --statement-ledger "${ledger}" --db "${db}" "${COMMON[@]}"
eq "leg6b: exit status" "${rc}" 0
has "leg6b: nothing uploaded, both LEDGER lines again" "upload=0 exists=2 duplicate=0 tagged=0 converged=0 skip-limit=0 failed=0" "${out}"
eqc "leg6b: both LEDGER lines" 2 count_re '^LEDGER ' "${out}"
eqc "leg6b: still two ledger rows (INSERT OR IGNORE)" 2 sqlite3 -batch "${db}" 'SELECT count(*) FROM paperless_uploads'
eqc "leg6b: both count as duplicates now" 2 count_in '(duplicate=1)' "${err}"
lacks_in "leg6b: nothing is duplicate 0 in a run that uploaded nothing" "(duplicate=0)" "${err}"
eqc "leg6b: the two patches converged, none sent" 0 calls PATCH "${API}/api/documents/"

echo "== leg 7: --limit and usage errors =="
state7="${scratch}/state-limit.tsv"
seed "${NAMES_BASE}" '{}' '{}'
reset_log
run -- --root "${tree}" --metadata "${meta}" --state "${state7}" --limit 1 "${COMMON[@]}"
eq "leg7: exit status" "${rc}" 0
eqc "leg7: one upload call" 1 calls POST "${API}/api/documents/post_document/"
eqc "leg7: one UPLOAD line" 1 count_re '^UPLOAD ' "${out}"
has "leg7: the first document in sorted order is the one uploaded" "UPLOAD ${sha_txt:0:12} doc=" "${out}"
eqc "leg7: the other three documents wait" 3 count_re '^SKIP-limit ' "${out}"
has "leg7: a SKIP-limit line is shaped like a plan line" "SKIP-limit ${sha_pdf:0:12} doc=- ${PDF_TITLE} | created=2024-03-05T12:00:00+01:00" "${out}"
has "leg7: the png counts as a document here" "SKIP-limit ${sha_png:0:12} doc=- letterhead |" "${out}"
has "leg7: the twin the upload made known is still EXISTS" "EXISTS ${sha_txt:0:12} doc=" "${out}"
has "leg7: summary counts" "upload=1 exists=1 duplicate=0 tagged=0 converged=0 skip-limit=3 failed=0" "${out}"
eqc "leg7: one state row" 1 lines "${state7}"
reset_log
run -- --root "${tree}" --bogus --state "${state7}" "${COMMON[@]}"
eq "leg7b: an unknown argument exits 1" "${rc}" 1
has_in "leg7b: the argument is named" "unknown argument: --bogus" "${err}"
run -- --state "${state7}" "${COMMON[@]}"
eq "leg7c: a missing --root exits 1" "${rc}" 1
has_in "leg7c: the reason is named" "--root is required" "${err}"
eqc "leg7d: a usage error makes no call" 0 n_calls

echo "== leg 8: --verify =="
# The stub knows six documents; the plan files are crafted like a saved
# stdout of an earlier run, other passes' lines included.
docs8=$(jq -n '{
  "600": {id: 600, title: "one", created: "2024-01-01T12:00:00+01:00", correspondent: null,
          document_type: 1, tags: [10, 11], custom_fields: [{field: 3, value: "Docs/one.pdf"}]},
  "601": {id: 601, title: "a", created: "2024-11-20T12:00:00+01:00", correspondent: null,
          document_type: null, tags: [10], custom_fields: [{field: 3, value: "Archive/b.txt ; Notes/a.txt"}]},
  "602": {id: 602, title: "dup", created: "2024-03-05T12:00:00+01:00", correspondent: null,
          document_type: null, tags: [10], custom_fields: []},
  "603": {id: 603, title: "long", created: "2024-02-01T12:00:00+01:00", correspondent: null,
          document_type: null, tags: [10],
          custom_fields: [{field: 3, value: "P/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-tail"}]},
  "610": {id: 610, title: "tag missing", created: "2024-02-29T12:00:00+01:00", correspondent: null,
          document_type: null, tags: [10, 14], custom_fields: [{field: 3, value: "Receipts/r.pdf"}]},
  "611": {id: 611, title: "no field", created: "2024-04-01T12:00:00+02:00", correspondent: null,
          document_type: null, tags: [10], custom_fields: []},
  "612": {id: 612, title: "moved", created: "2024-03-06T09:30:00+01:00", correspondent: null,
          document_type: null, tags: [10], custom_fields: [{field: 3, value: "Receipts/m.pdf"}]},
  "613": {id: 613, title: "elsewhere", created: "2024-06-01T12:00:00+02:00", correspondent: null,
          document_type: null, tags: [10], custom_fields: [{field: 3, value: "Elsewhere/doc.pdf"}]}
}')
seed "${NAMES_FULL}" "${docs8}" '{}'
long_head="P/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
plan_ok="${scratch}/plan-ok.txt"
{
  printf 'UPLOAD abcdef123456 doc=600 %s | created=2024-01-01T12:00:00+01:00 type=Invoice correspondent=Café Süd GmbH tags=google-drive,Docs source_path=Docs/one.pdf\n' "${PDF_TITLE}"
  printf 'EXISTS 0123456789ab doc=601 a | created=2024-11-20T12:00:00+01:00 type=- correspondent=- tags=google-drive source_path=Archive/b.txt ; Notes/a.txt\n'
  printf 'DUPLICATE 001122334455 doc=602 dup | created=2024-03-05T12:00:00+01:00 type=- correspondent=- tags=google-drive source_path=Finance/x.pdf\n'
  printf 'EXISTS 4455667788aa doc=603 long | created=2024-02-01T12:00:00+01:00 type=- correspondent=- tags=google-drive source_path=%s/zzz\n' "${long_head}"
  printf '# files=9 planned=9 document=4 upload=3 exists=1 duplicate=0 failed=0\n'
} >"${plan_ok}"
reset_log
run -- --verify "${plan_ok}" "${COMMON[@]}"
eq "leg8: exit status" "${rc}" 0
eqc "leg8: every document is VERIFY-OK" 4 count_re '^VERIFY-OK doc=' "${out}"
eqc "leg8: no VERIFY-DIFF line" 0 count_re '^VERIFY-DIFF' "${out}"
has "leg8: the duplicate needs no source_path field" "VERIFY-OK doc=602" "${out}"
has "leg8: the source_path check only reads the first 40 characters" "VERIFY-OK doc=603" "${out}"
has "leg8: the summary counts" "# verify: planned=4 ok=4 differs=0 unreadable=0 notes=0" "${out}"

has_in "leg8: the progress names the plan" "verify: 4 planned document(s)" "${err}"

# leg8g: the archive pass prints an existing document as EXISTS+tag or as
# EXISTS(tagging failed); both are read back, the second with its missing tag.
plan_forms="${scratch}/plan-forms.txt"
{
  printf 'EXISTS+tag abcdef123456 doc=600 %s | created=2024-01-01T12:00:00+01:00 type=Invoice correspondent=- tags=google-drive,Docs source_path=Docs/one.pdf\n' "${PDF_TITLE}"
  printf 'EXISTS(tagging failed) 89abcdef0123 doc=610 tag missing | created=2024-02-29T12:00:00+01:00 type=- correspondent=- tags=google-drive,Docs source_path=Receipts/r.pdf\n'
} >"${plan_forms}"
reset_log
run -- --verify "${plan_forms}" "${COMMON[@]}"
eq "leg8g: exit status" "${rc}" 2
has "leg8g: EXISTS+tag is read back as an existing document" "VERIFY-OK doc=600" "${out}"
has "leg8g: EXISTS(tagging failed) is read back, and its missing tag is the difference" "VERIFY-DIFF doc=610 tag-missing:Docs" "${out}"
has "leg8g: the summary counts" "# verify: planned=2 ok=1 differs=1 unreadable=0 notes=0" "${out}"
plan_diff="${scratch}/plan-diff.txt"
{
  printf 'UPLOAD aaa111bbb222 doc=610 tag missing | created=2024-02-29T12:00:00+01:00 type=- correspondent=- tags=google-drive,Docs source_path=Receipts/r.pdf\n'
  printf 'UPLOAD bbb333ccc444 doc=611 no field | created=2024-04-01T12:00:00+02:00 type=- correspondent=- tags=google-drive source_path=Receipts/f.pdf\n'
  printf 'UPLOAD ddd777eee888 doc=612 moved | created=2024-03-05T12:00:00+01:00 type=- correspondent=- tags=google-drive source_path=Receipts/m.pdf\n'
} >"${plan_diff}"
run -- --verify "${plan_diff}" "${COMMON[@]}"
eq "leg8b: exit status is 2" "${rc}" 2
has "leg8b: the missing tag is named" "VERIFY-DIFF doc=610 tag-missing:Docs" "${out}"
has "leg8b: no source_path field at all" "VERIFY-DIFF doc=611 no-source-path" "${out}"
has "leg8b: created differs with both timestamps" \
  "VERIFY-DIFF doc=612 created-differs:2024-03-06T09:30:00+01:00|2024-03-05T12:00:00+01:00" "${out}"
eqc "leg8b: no VERIFY-OK line" 0 count_re '^VERIFY-OK' "${out}"
has "leg8b: the summary counts" "# verify: planned=3 ok=0 differs=3 unreadable=0 notes=0" "${out}"
plan_sp="${scratch}/plan-sp.txt"
printf 'UPLOAD eee999fff000 doc=613 elsewhere | created=2024-06-01T12:00:00+02:00 type=- correspondent=- tags=google-drive source_path=Receipts/x.pdf\n' >"${plan_sp}"
run -- --verify "${plan_sp}" "${COMMON[@]}"
eq "leg8c: exit status is 2" "${rc}" 2
has "leg8c: a source_path that does not start with the planned path" \
  "VERIFY-DIFF doc=613 source-path-differs" "${out}"
has "leg8c: the summary counts" "# verify: planned=1 ok=0 differs=1 unreadable=0 notes=0" "${out}"

# leg8h: the archive pass leaves the day of a document that existed before it,
# so a differing day on an EXISTS line is a note and the run still converges.
plan_note="${scratch}/plan-note.txt"
{
  printf 'EXISTS ccc555ddd666 doc=612 moved | created=2024-03-05T12:00:00+01:00 type=- correspondent=- tags=google-drive source_path=Receipts/m.pdf\n'
} >"${plan_note}"
reset_log
run -- --verify "${plan_note}" "${COMMON[@]}"
eq "leg8h: exit status" "${rc}" 0
has "leg8h: the differing day of an existing document is a note with both timestamps" \
  "VERIFY-NOTE doc=612 created-differs:2024-03-06T09:30:00+01:00|2024-03-05T12:00:00+01:00" "${out}"
has "leg8h: the document is still VERIFY-OK" "VERIFY-OK doc=612" "${out}"
eqc "leg8h: no VERIFY-DIFF line" 0 count_re '^VERIFY-DIFF' "${out}"
has "leg8h: the summary counts the note" "# verify: planned=1 ok=1 differs=0 unreadable=0 notes=1" "${out}"
plan_dead="${scratch}/plan-dead.txt"
printf 'UPLOAD ddd777eee888 doc=620 gone | created=2024-05-01T12:00:00+02:00 type=- correspondent=- tags=google-drive source_path=Receipts/g.pdf\n' >"${plan_dead}"
run -- --verify "${plan_dead}" "${COMMON[@]}"
eq "leg8d: exit status is 2" "${rc}" 2
has "leg8d: the unreadable document is VERIFY-UNREADABLE" "VERIFY-UNREADABLE doc=620" "${out}"
lacks "leg8d: unreadable is never a VERIFY-DIFF" "VERIFY-DIFF doc=620" "${out}"
eqc "leg8d: no VERIFY-OK line" 0 count_re '^VERIFY-OK' "${out}"
has "leg8d: the summary counts it under unreadable" "# verify: planned=1 ok=0 differs=0 unreadable=1 notes=0" "${out}"
# the same matching run again, now watched: GET requests only
reset_log
run -- --verify "${plan_ok}" "${COMMON[@]}"
eq "leg8e: exit status" "${rc}" 0
n_calls_verify=$(n_calls)
check "leg8e: the run made calls" test "${n_calls_verify}" -gt 0
eqc "leg8e: every call was a GET" "${n_calls_verify}" count_re_in '^METHOD GET ' "${log}"
eqc "leg8e: no POST" 0 count_re_in '^METHOD POST ' "${log}"
eqc "leg8e: no PATCH" 0 count_re_in '^METHOD PATCH ' "${log}"
eqc "leg8e: no PUT" 0 count_re_in '^METHOD PUT ' "${log}"
eqc "leg8e: no DELETE" 0 count_re_in '^METHOD DELETE ' "${log}"
plan_empty="${scratch}/plan-empty.txt"
{
  printf 'UNMATCHED reason=no-candidate 001122334455 doc=602 dup\n'
  printf '# files=9 planned=0 failed=0\n'
} >"${plan_empty}"
reset_log
run -- --verify "${plan_empty}" "${COMMON[@]}"
eq "leg8f: exit status" "${rc}" 1
has_in "leg8f: the reason is named" "no document line" "${err}"
eqc "leg8f: a usage error makes no call" 0 n_calls

echo "== leg 9: the default unmatched-out under XDG_STATE_HOME =="
vlink="${scratch}/vlink"
fx "${vlink}" "Receipts/2024-03-02 Verknuepft.pdf" 'pdf v1'
fx "${vlink}" "Receipts/2024-03-04 Offen.pdf" 'pdf v2'
sha_v1=$(sha_of "${vlink}/Receipts/2024-03-02 Verknuepft.pdf")
sha_v2=$(sha_of "${vlink}/Receipts/2024-03-04 Offen.pdf")
meta9="${scratch}/meta-vlink.tsv"
{
  row path sha256 kind doc_date issuer recipient amount currency invoice_no title notes entity source_tag
  row "Receipts/2024-03-02 Verknuepft.pdf" "" receipt 2024-03-02 "Nord Handel GmbH" "" 88.50 EUR RE-2024-000117 "" "" "" ""
  row "Receipts/2024-03-04 Offen.pdf" "" receipt 2024-03-04 "" "" 5.00 EUR "" "" "" "" ""
} >"${meta9}"
tx9="${scratch}/tx-vlink.tsv"
{
  row id provider balance_id amount_value amount_currency total_amount_value type status description reference merchant_name date related_transaction_id
  row bank-tx-1 bank chk-1 -8850 EUR -8850 transfer booked "Lastschrift RE-2024-000117 Nord Handel" "" "" 2024-03-02T10:00:00+01:00 ""
} >"${tx9}"
docs9=$(jq -n '{
  "630": {id: 630, title: "Verknuepft", created: "2024-03-02T12:00:00+01:00", correspondent: null,
          document_type: 1, tags: [10], custom_fields: []},
  "631": {id: 631, title: "Offen", created: "2024-03-04T12:00:00+01:00", correspondent: null,
          document_type: 1, tags: [10], custom_fields: []}
}')
state9="${scratch}/state-vlink.tsv"
{
  row sha256 document_id origin
  row "${sha_v1}" 630 uploaded
  row "${sha_v2}" 631 uploaded
} >"${state9}"
seed "${NAMES_FULL}" "${docs9}" '{}'
xdg9="${scratch}/xdg-state"
reset_log
run XDG_STATE_HOME="${xdg9}" -- --root "${vlink}" --metadata "${meta9}" --state "${state9}" \
  --link --tx "${tx9}" "${COMMON[@]}"
eq "leg9: exit status" "${rc}" 0
has "leg9: the reference receipt is linked" "LINK how=reference ${sha_v1:0:12} doc=630 bank/receipt/bank-tx-1" "${out}"
has "leg9: the other receipt stays unmatched" "UNMATCHED reason=no-candidate ${sha_v2:0:12} doc=631" "${out}"
unmatched_default=$(sed -n 's/^# unmatched-out: //p' <<<"${out}")
check "leg9: the summary names the default file" test -n "${unmatched_default}"
has "leg9: the summary line" "# unmatched-out: ${unmatched_default}" "${out}"
eqc "leg9: it sits in XDG_STATE_HOME/archive-corpus-tree" "${xdg9}/archive-corpus-tree" dirname "${unmatched_default}"
matches "leg9: its name carries a UTC stamp" '^unmatched-[0-9]{8}T[0-9]{6}Z\.tsv$' "$(basename "${unmatched_default}")"
check "leg9: the file exists" test -f "${unmatched_default}"
eqc "leg9: header plus the one unmatched row" 2 lines "${unmatched_default}"
has_in "leg9: the unmatched row" "${sha_v2}	631	no-candidate	2024-03-04	5.00	EUR	Receipts/2024-03-04 Offen.pdf" "${unmatched_default}"
lacks_in "leg9: the linked receipt is not in it" "${sha_v1}" "${unmatched_default}"
# the same run with an explicit --unmatched-out writes nothing under XDG_STATE_HOME
seed "${NAMES_FULL}" "${docs9}" '{}'
state9b="${scratch}/state-vlink-b.tsv"
{
  row sha256 document_id origin
  row "${sha_v1}" 630 uploaded
  row "${sha_v2}" 631 uploaded
} >"${state9b}"
xdg9b="${scratch}/xdg-state-explicit"
unmatched9b="${scratch}/unmatched-explicit.tsv"
run XDG_STATE_HOME="${xdg9b}" -- --root "${vlink}" --metadata "${meta9}" --state "${state9b}" \
  --link --tx "${tx9}" --unmatched-out "${unmatched9b}" "${COMMON[@]}"
eq "leg9b: exit status" "${rc}" 0
eqc "leg9b: the explicit file is written" 2 lines "${unmatched9b}"
check "leg9b: nothing is created under XDG_STATE_HOME" test ! -e "${xdg9b}"
lacks "leg9b: no unmatched-out summary line" "# unmatched-out:" "${out}"

echo "PASS: archive-corpus-tree fixture all legs green"
echo "${checks} checks, 0 failed"
