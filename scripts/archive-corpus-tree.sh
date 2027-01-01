#!/usr/bin/env bash
# Archive a document tree into Paperless-ngx with deterministic metadata and a
# provenance field, and link the receipts among them to bank-sync transactions.
#
# This is the tree-shaped sibling of archive-qonto-corpus.sh: the corpus is any
# exported folder tree, an optional metadata TSV supplies per-file facts, and
# every name handled here comes from that tree at run time.
#
# What every archived document gets:
#   * a title from the metadata row or from its file name,
#   * a created date at noon (summer / winter UTC offset) so the calendar day
#     never shifts when Paperless or a viewer re-renders the time,
#   * a correspondent and a document type looked up by name and never created
#     silently (correspondents only with --create-correspondents),
#   * the source tag, an entity tag from the row or from the first path
#     segment, and the amex tag when the path says so,
#   * the custom field source_path listing every corpus path with the same bytes.
# Receipts and invoices additionally get bank_sync_receipt / bank_sync_tx_url once
# they are linked to a bank-sync transaction (--link); statements are recorded in
# the bank-sync ledger (--statement-ledger).
#
# Idempotence:
#   * files are keyed by SHA-256; the state file remembers which Paperless
#     document holds which checksum, and Paperless's own checksum filter and
#     duplicate check are the fallbacks, so re-runs never upload twice,
#   * tags and custom fields are patched additively after reading the document
#     back, and only when something is actually missing,
#   * a document that already carries a bank_sync_receipt value is reported and
#     never overwritten; ledger rows are INSERT OR IGNORE.
#
# Non-document files are classified (junk, secret, media, web-source, asset,
# container, bank-data, other, and skipped by a metadata row of kind "skip")
# and listed as SKIP-<class>. Secrets are never
# uploaded. In --dry-run nothing is written anywhere except --links-out and
# --unmatched-out; Paperless is not contacted and no token is read.
#
# With --verify FILE the script is a pure read-back: it compares every
# document a saved plan output names (UPLOAD, EXISTS, DUPLICATE lines) with
# what Paperless holds now -- every planned tag present, a source_path that
# starts with the planned path (UPLOAD and EXISTS only), created on the
# planned day -- and prints VERIFY-OK or VERIFY-DIFF per document plus a
# "# verify" summary. A document that cannot be read is counted as
# unreadable, never as a difference; a differing day on a document that
# existed before the run is a VERIFY-NOTE and counts as none. GET requests
# only; --root and --state are not needed and not read.
#
# Usage:
#   archive-corpus-tree.sh --root DIR --state FILE [options]
#
#     --root DIR                 corpus root; files are addressed by their path relative to it
#     --metadata FILE            TSV, optional header, rows keyed by path, columns:
#                                path sha256 kind doc_date issuer recipient amount currency
#                                invoice_no title notes entity [source_tag]
#                                kind: receipt invoice statement contract tax legal letter
#                                spreadsheet text other (default other); skip: the row's word that
#                                the file is no document, it is never archived
#     --state FILE               TSV sha256 <TAB> document_id <TAB> origin (uploaded|existing);
#                                learned lookups, appended to as the run progresses
#     --url URL                  Paperless base URL (default http://127.0.0.1:2892)
#     --token-file PATH          env-style file holding BANK_SYNC_PAPERLESS_TOKEN=...
#                                (default /run/bank-sync-paperless/env)
#     --source-tag NAME          tag of every archived document (default google-drive);
#                                a non-empty metadata source_tag column overrides it per file
#     --asset-dirs LIST          comma-separated folder names whose files are assets even
#                                when they are images or pdfs; adds to the default list
#                                (logo, logos, fonts, document fonts, assets, public photos,
#                                video originals)
#     --only PREFIX              plan only paths starting with PREFIX (relative to --root)
#     --limit N                  upload at most N new documents in this run (0 = all)
#     --create-correspondents    create correspondents for issuers that do not exist yet
#     --tag-existing             also add tags and source_path to existing documents
#     --link                     run the receipt link pass after the archive pass (needs --tx)
#     --tx FILE                  transactions TSV WITH header:
#                                id provider balance_id amount_value amount_currency
#                                total_amount_value type status description reference
#                                merchant_name date related_transaction_id
#     --links-out FILE           TSV of matched links (written in --dry-run too)
#     --unmatched-out FILE       TSV of unmatched receipts (written in --dry-run too);
#                                --link without it writes one to
#                                ${XDG_STATE_HOME:-~/.local/state}/archive-corpus-tree/
#                                and names it in the summary
#     --bank-sync-url URL        dashboard base for bank_sync_tx_url (default https://banksync.home.lan)
#     --statement-ledger FILE    TSV with header provider balance_id window_start window_end
#                                currency relpath; records each statement in --db
#     --db PATH                  bank-sync sqlite database, written only with --statement-ledger
#     --dry-run                  print the plan and every write it would make
#     --verify FILE              read-back mode: compare every document the saved plan
#                                output FILE names with what the server holds now;
#                                GET requests only, --root and --state are not
#                                needed; exit 0 when everything matches, 2 on a
#                                difference or an unreadable document, 1 for a plan
#                                without document lines
#
# Output: one plan line per file on stdout (UPLOAD, EXISTS, DUPLICATE, FAILED,
# SKIP-<class>, then LINK / UNMATCHED / ALREADY-LINKED / LEDGER for the later
# passes; in --verify VERIFY-OK / VERIFY-DIFF / VERIFY-UNREADABLE), followed
# by a summary prefixed with "# ". Progress goes to stderr.
#
# Exit codes: 0 converged or everything planned was done, and in --verify no
# difference and nothing unreadable; 1 usage or configuration error; 2 one or
# more uploads or patches failed (listed in the summary), or --verify found a
# difference or an unreadable document.
set -euo pipefail

usage() {
  sed -n '2,101p' "$0" | sed 's/^# \{0,1\}//'
}

log() {
  # The timestamp is fetched on its own line: a date(1) failure must not hide
  # behind the exit status of printf.
  local now
  now=$(date -u +%FT%TZ)
  printf '%s %s\n' "${now}" "$*" >&2
}
warn() { log "WARN: $*"; }
die() {
  log "ERROR: $*"
  exit 1
}

DEFAULT_URL="http://127.0.0.1:2892"
DEFAULT_TOKEN_FILE="/run/bank-sync-paperless/env"
DEFAULT_BANK_SYNC_URL="https://banksync.home.lan"

ROOT=""
METADATA=""
STATE=""
URL=${DEFAULT_URL}
TOKEN_FILE=${DEFAULT_TOKEN_FILE}
TOKEN=""
SOURCE_TAG="google-drive"
ASSET_DIRS_OPTION=""
ONLY=""
LIMIT=0
CREATE_CORRESPONDENTS=0
TAG_EXISTING=0
LINK=0
TX=""
LINKS_OUT=""
UNMATCHED_OUT=""
BANK_SYNC_URL=${DEFAULT_BANK_SYNC_URL}
STATEMENT_LEDGER=""
DB=""
DRY_RUN=0
VERIFY_PLAN=""
UNMATCHED_DEFAULT_OUT=""

while (($#)); do
  case "$1" in
  --root)
    ROOT=${2:?}
    shift 2
    ;;
  --metadata)
    METADATA=${2:?}
    shift 2
    ;;
  --state)
    STATE=${2:?}
    shift 2
    ;;
  --url)
    URL=${2:?}
    shift 2
    ;;
  --token-file)
    TOKEN_FILE=${2:?}
    shift 2
    ;;
  --source-tag)
    SOURCE_TAG=${2:?}
    shift 2
    ;;
  --asset-dirs)
    ASSET_DIRS_OPTION=${2:?}
    shift 2
    ;;
  --only)
    ONLY=${2:?}
    shift 2
    ;;
  --limit)
    LIMIT=${2:?}
    shift 2
    ;;
  --create-correspondents)
    CREATE_CORRESPONDENTS=1
    shift
    ;;
  --tag-existing)
    TAG_EXISTING=1
    shift
    ;;
  --link)
    LINK=1
    shift
    ;;
  --tx)
    TX=${2:?}
    shift 2
    ;;
  --links-out)
    LINKS_OUT=${2:?}
    shift 2
    ;;
  --unmatched-out)
    UNMATCHED_OUT=${2:?}
    shift 2
    ;;
  --bank-sync-url)
    BANK_SYNC_URL=${2:?}
    shift 2
    ;;
  --statement-ledger)
    STATEMENT_LEDGER=${2:?}
    shift 2
    ;;
  --db)
    DB=${2:?}
    shift 2
    ;;
  --dry-run)
    DRY_RUN=1
    shift
    ;;
  --verify)
    VERIFY_PLAN=${2:?}
    shift 2
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *) die "unknown argument: $1 (see --help)" ;;
  esac
done

URL=${URL%/}
# --only is a path prefix relative to the root: one spelling for all.
ONLY=${ONLY#./}
ONLY=${ONLY%/}
if [[ -n ${VERIFY_PLAN} ]]; then
  # --verify reads back what the server holds: the plan file is the only
  # input, --root, the corpus and the state are not touched.
  [[ -r ${VERIFY_PLAN} ]] || die "verify plan not readable: ${VERIFY_PLAN}"
else
  [[ -n ${ROOT} ]] || die "--root is required"
  [[ -d ${ROOT} ]] || die "--root is not a directory: ${ROOT}"
  [[ -n ${STATE} ]] || die "--state is required"
fi
[[ ${LIMIT} =~ ^[0-9]+$ ]] || die "--limit must be a non-negative integer: ${LIMIT}"
command -v jq >/dev/null || die "jq not found"
command -v sha256sum >/dev/null || die "sha256sum not found"
if [[ -n ${METADATA} ]]; then
  [[ -r ${METADATA} ]] || die "metadata file not readable: ${METADATA}"
fi
if ((LINK)); then
  [[ -n ${TX} ]] || die "--link needs --tx"
  [[ -r ${TX} ]] || die "transactions file not readable: ${TX}"
fi
if [[ -n ${STATEMENT_LEDGER} ]]; then
  [[ -r ${STATEMENT_LEDGER} ]] || die "statement ledger file not readable: ${STATEMENT_LEDGER}"
  [[ -n ${DB} ]] || die "--statement-ledger needs --db"
  command -v sqlite3 >/dev/null || die "sqlite3 not found"
fi

# read_token: TOKEN gets BANK_SYNC_PAPERLESS_TOKEN out of the env-style file.
read_token() {
  TOKEN=$(sed -n 's/^BANK_SYNC_PAPERLESS_TOKEN=//p' "${TOKEN_FILE}")
  # An env-style file may quote its value; the quotes belong to the syntax.
  TOKEN=${TOKEN#[\"\']}
  TOKEN=${TOKEN%[\"\']}
  [[ -n ${TOKEN} ]] || die "no BANK_SYNC_PAPERLESS_TOKEN in ${TOKEN_FILE}"
}

if [[ -n ${VERIFY_PLAN} ]]; then
  # --verify reads back what the server holds: the plan file is the only
  # input, --root, the corpus and the state are not touched. Curl and the
  # token are demanded later, in verify_pass, so a plan without document
  # lines is reported first.
  [[ -r ${VERIFY_PLAN} ]] || die "verify plan not readable: ${VERIFY_PLAN}"
elif ((DRY_RUN == 0)); then
  command -v curl >/dev/null || die "curl not found"
  [[ -r ${TOKEN_FILE} ]] || die "paperless token file not readable: ${TOKEN_FILE}"
  read_token
  # Only the write passes need the state file to be appendable; checked here
  # so a read-only location fails before the first upload, not after it.
  if [[ -e ${STATE} ]]; then
    [[ -w ${STATE} ]] || die "state file not writable: ${STATE}"
  else
    [[ -w $(dirname -- "${STATE}") ]] || die "state file directory not writable: ${STATE}"
  fi
  if [[ -n ${STATEMENT_LEDGER} ]]; then
    [[ -w ${DB} ]] || die "database not writable: ${DB}"
  fi
fi

TMPDIR_RUN=$(mktemp -d)
trap 'rm -rf "${TMPDIR_RUN}"' EXIT

# ── Paperless access ──────────────────────────────────────────────────────

CURL_RC=0

# curl_with_token <curl args>: stdout carries curl's output. The token never
# enters a process list: -K - reads curl's config from stdin, so the
# Authorization header is not part of any argv. Called as a plain command with
# its stdout redirected to a file, never inside a command substitution: that
# way CURL_RC, the transport status, is set in the caller's own shell.
curl_with_token() {
  CURL_RC=0
  printf 'header = "Authorization: Token %s"\n' "${TOKEN}" | command curl -K - "$@" || CURL_RC=$?
  return 0
}

API_CODE=""
API_BODY=""
API_SNIPPET=""

# api_call <method> <path> [json]: API_CODE and API_BODY get the answer.
api_call() {
  local method=$1 path=$2 data=${3-}
  local out="${TMPDIR_RUN}/body"
  local -a args=(-sS -o "${out}" -w '%{http_code}' -X "${method}" "${URL}${path}" --connect-timeout 20)
  if [[ -n ${data} ]]; then
    args+=(--data-binary "${data}" -H 'Content-Type: application/json')
  fi
  curl_with_token "${args[@]}" >"${TMPDIR_RUN}/curl-out"
  # A transport failure is an environment problem, not a failed item: stop
  # before a half-applied plan leaves the state file behind the archive.
  if ((CURL_RC != 0)); then
    die "Paperless unreachable at ${URL} (curl exit ${CURL_RC})"
  fi
  API_CODE=$(<"${TMPDIR_RUN}/curl-out")
  API_BODY=$(<"${out}")
  return 0
}

# body_snippet: API_SNIPPET gets the head of the last response body, for error
# messages that would otherwise dump a whole document.
body_snippet() {
  API_SNIPPET=${API_BODY:0:300}
  return 0
}

urlencode() { jq -rn --arg v "$1" '$v | @uri'; }

sql_quote() { printf "'%s'" "${1//\'/\'\'}"; }

# form_quote <text>: curl's -F reads ';' in a plain value as the start of a
# type=/filename= option and strips quotes and edge spaces, so free text is
# wrapped in double quotes with '"' and '\' backslash-escaped - the form its
# manual prescribes. source_path always holds " ; " once a document has two paths.
form_quote() {
  local s=${1//\\/\\\\}
  s=${s//\"/\\\"}
  printf '"%s"' "${s}"
}

declare -A NAME_CACHE=()
NAME_ID=""

# lookup_named <endpoint> <name>: NAME_ID gets the id of the object carrying
# exactly that name, "" when there is none. The filter is only case-insensitive
# server side and not a filter at all for some names, so the name is compared
# again here. Answers are cached: the same tag names recur for every file.
lookup_named() {
  NAME_ID=""
  local endpoint=$1 name=$2 enc id found
  local key="${endpoint}|${name,,}"
  if [[ -n ${NAME_CACHE[${key}]+x} ]]; then
    NAME_ID=${NAME_CACHE[${key}]}
    return 0
  fi
  enc=$(urlencode "${name}")
  api_call GET "/api/${endpoint}/?name__iexact=${enc}&page_size=1"
  if [[ ${API_CODE} != 200 ]]; then
    body_snippet
    die "GET /api/${endpoint}/ -> HTTP ${API_CODE}: ${API_SNIPPET}"
  fi
  id=$(jq -r '.results[0].id // empty' <<<"${API_BODY}")
  found=$(jq -r '.results[0].name // ""' <<<"${API_BODY}")
  if [[ -n ${id} && ${found,,} == "${name,,}" ]]; then
    NAME_CACHE[${key}]=${id}
  else
    NAME_CACHE[${key}]=""
  fi
  NAME_ID=${NAME_CACHE[${key}]}
  return 0
}

# ensure_named <endpoint> <name> [extra json]: like lookup_named, but creates
# the object when it is missing. Tags get algorithm 0 (no automatic matching)
# and no inbox flag so nothing is ever tagged by Paperless on its own.
ensure_named() {
  local endpoint=$1 name=$2 extra=${3:-'{}'}
  local payload
  lookup_named "${endpoint}" "${name}"
  if [[ -z ${NAME_ID} ]]; then
    payload=$(jq -cn --arg n "${name}" --argjson extra "${extra}" '{name: $n} + $extra')
    api_call POST "/api/${endpoint}/" "${payload}"
    if [[ ${API_CODE} != 201 ]]; then
      body_snippet
      die "POST /api/${endpoint}/ (${name}) -> HTTP ${API_CODE}: ${API_SNIPPET}"
    fi
    NAME_ID=$(jq -r '.id' <<<"${API_BODY}")
    NAME_CACHE["${endpoint}|${name,,}"]=${NAME_ID}
    log "created ${endpoint} '${name}' (id ${NAME_ID})"
  fi
  case ${NAME_ID} in
  "" | *[!0-9]*) die "non-numeric id for ${endpoint} '${name}': '${NAME_ID}'" ;;
  *) ;;
  esac
  return 0
}

FIND_ID=""

# find_doc_by_sha <sha>: FIND_ID gets the smallest id of the documents Paperless
# already holds with these bytes, "" when there is none. The response hides the
# checksum value but the filter still works, so the count decides.
find_doc_by_sha() {
  FIND_ID=""
  api_call GET "/api/documents/?checksum__iexact=${1}&page_size=5&truncate_content=true"
  if [[ ${API_CODE} != 200 ]]; then
    # Not fatal: an upload that follows is still caught by Paperless's own
    # duplicate check, which reports the existing id.
    warn "checksum lookup for ${1:0:12} -> HTTP ${API_CODE}"
    return 0
  fi
  FIND_ID=$(jq -r 'if (.count // 0) > 0 then ([.results[].id] | min) else "" end' <<<"${API_BODY}")
  return 0
}

TASK_KIND=timeout
TASK_ID=""
TASK_MSG=""

# wait_task <task id>: TASK_KIND gets ok (TASK_ID = new document), duplicate
# (TASK_ID = the document Paperless already holds, trash included), failed
# (TASK_MSG says why) or timeout.
wait_task() {
  local task=$1 i status detail
  TASK_KIND=timeout
  TASK_ID=""
  TASK_MSG=""
  for ((i = 0; i < 300; i++)); do
    sleep 2
    api_call GET "/api/tasks/?task_id=${task}"
    if [[ ${API_CODE} != 200 ]]; then
      TASK_KIND=failed
      TASK_MSG="task query -> HTTP ${API_CODE}"
      return 0
    fi
    status=$(jq -r '.results[0].status // empty' <<<"${API_BODY}")
    case ${status} in
    success | complete)
      # The new id is the related document; older task results carry it in
      # result_data instead.
      TASK_ID=$(jq -r '
        [(.results[0].related_document, .results[0].result_data.document_id,
          .results[0].related_document_ids[]?) | select(. != null)
         | if type == "object" then .id else . end] | first // empty' <<<"${API_BODY}")
      if [[ -n ${TASK_ID} ]]; then
        TASK_KIND=ok
      else
        TASK_KIND=failed
        TASK_MSG="task succeeded without a document id"
      fi
      return 0
      ;;
    failure)
      TASK_ID=$(jq -r '.results[0].result_data.duplicate_of // empty' <<<"${API_BODY}")
      if [[ -n ${TASK_ID} ]]; then
        TASK_KIND=duplicate
      else
        detail=$(jq -c '.results[0].result_data // {}' <<<"${API_BODY}")
        TASK_KIND=failed
        TASK_MSG="task failed: ${detail}"
      fi
      return 0
      ;;
    *) ;;
    esac
  done
  TASK_MSG="task did not finish within 10 minutes"
  return 0
}

UPLOAD_KIND=failed
UPLOAD_ID=""
UPLOAD_MSG=""
declare -a UP_TAG_IDS=()
UP_CF=""

# upload_document <file> <title> <created> <correspondent id|""> <type id|"">:
# posts the file with the tag ids in UP_TAG_IDS and the custom field text in
# UP_CF; reports through UPLOAD_KIND / UPLOAD_ID / UPLOAD_MSG.
upload_document() {
  local file=$1 title=$2 created=$3 corr=$4 dtype=$5
  local out="${TMPDIR_RUN}/upload-body" code rc task id fq_title fq_cf snippet
  local orig=${file}
  UPLOAD_KIND=failed
  UPLOAD_ID=""
  UPLOAD_MSG=""
  # curl's -F "@" parser cannot read a path containing a comma or semicolon
  # (live-proven by the Qonto script: identical bytes succeed from a clean name
  # and fail under a comma'd one, and an unquoted ;filename= breaks the same
  # way). Every such source is routed through a comma-free symlink whose
  # ,->_ sanitized basename is what Paperless keeps as the original file name.
  if [[ ${file} == *[,\;\"]* ]]; then
    local safe="${TMPDIR_RUN}/${orig##*/}"
    safe=${safe//,/_}
    safe=${safe//;/_}
    safe=${safe//\"/_}
    ln -sf -- "${orig}" "${safe}"
    file=${safe}
  fi
  if [[ ${file} == *[,\;\"]* ]]; then
    UPLOAD_MSG="upload path still contains ',', ';' or '\"' (TMPDIR?)"
    return 0
  fi
  fq_title=$(form_quote "${title}")
  fq_cf=$(form_quote "${UP_CF}")
  local -a args=(-sS -o "${out}" -w '%{http_code}' -X POST
    "${URL}/api/documents/post_document/"
    -F "document=@${file}"
    -F "title=${fq_title}"
    -F "created=${created}")
  [[ -n ${corr} ]] && args+=(-F "correspondent=${corr}")
  [[ -n ${dtype} ]] && args+=(-F "document_type=${dtype}")
  for id in "${UP_TAG_IDS[@]}"; do
    args+=(-F "tags=${id}")
  done
  args+=(-F "custom_fields=${fq_cf}")
  curl_with_token "${args[@]}" >"${TMPDIR_RUN}/curl-out"
  rc=${CURL_RC}
  if ((rc != 0)); then
    UPLOAD_MSG="curl exit ${rc}"
    return 0
  fi
  code=$(<"${TMPDIR_RUN}/curl-out")
  if [[ ${code} != 200 ]]; then
    snippet=$(head -c 300 "${out}")
    UPLOAD_MSG="HTTP ${code}: ${snippet}"
    return 0
  fi
  task=$(jq -r '.' <"${out}")
  if [[ -z ${task} || ${task} == null ]]; then
    snippet=$(head -c 300 "${out}")
    UPLOAD_MSG="no task id in the response: ${snippet}"
    return 0
  fi
  wait_task "${task}"
  UPLOAD_KIND=${TASK_KIND}
  UPLOAD_ID=${TASK_ID}
  UPLOAD_MSG=${TASK_MSG}
  return 0
}

# cf_json <field id> <value>...: prints the custom field list Paperless expects
# in a patch, [{"field": id, "value": v}, ...], built by jq so every value is
# escaped once and correctly.
cf_json() {
  jq -cn --args '$ARGS.positional | [range(0; length; 2) as $i | {field: (.[$i] | tonumber), value: .[$i + 1]}]' "$@"
}

PATCH_RC=0

# patch_document <docid> <tag ids csv> <planned custom fields json> [current json]:
# tags = existing ∪ planned, custom_fields = existing plus the planned fields
# still missing. PATCH replaces both lists wholesale, which is why the document
# is read first and the complete lists are sent; title, created, correspondent
# and document type are never part of a patch. PATCH_RC: 0 patched, 2 already
# converged, 1 failed.
patch_document() {
  local docid=$1 tags_csv=$2 planned=$3 current=${4-}
  local tags_json cf_json same payload
  PATCH_RC=0
  if [[ -z ${current} ]]; then
    api_call GET "/api/documents/${docid}/?truncate_content=true"
    if [[ ${API_CODE} != 200 ]]; then
      warn "GET document ${docid} -> HTTP ${API_CODE}"
      PATCH_RC=1
      return 0
    fi
    current=${API_BODY}
  fi
  tags_json=$(jq -c --argjson add "[${tags_csv}]" '(.tags // []) + $add | unique' <<<"${current}")
  cf_json=$(jq -c --argjson planned "${planned}" '
    (.custom_fields // []) as $existing
    | ($existing | map(.field)) as $have
    | ($planned | map(select(.field as $f | ($have | index($f)) == null))) as $add
    | ($existing + $add) | sort_by(.field)' <<<"${current}")
  same=$(jq -cn --argjson cur "${current}" --argjson tags "${tags_json}" --argjson cf "${cf_json}" '
    (($cur.tags // []) | sort) == ($tags | sort)
    and (($cur.custom_fields // []) | sort_by(.field)) == ($cf | sort_by(.field))')
  if [[ ${same} == true ]]; then
    PATCH_RC=2
    return 0
  fi
  payload=$(jq -cn --argjson tags "${tags_json}" --argjson cf "${cf_json}" '{tags: $tags, custom_fields: $cf}')
  api_call PATCH "/api/documents/${docid}/" "${payload}"
  if [[ ${API_CODE} != 200 ]]; then
    body_snippet
    warn "PATCH document ${docid} -> HTTP ${API_CODE}: ${API_SNIPPET}"
    PATCH_RC=1
  fi
  return 0
}

# ── small helpers ──────────────────────────────────────────────────────────

declare -A COUNT=()
# A key of the counters carries no hyphen: bump replaces every hyphen of the
# name it is given by an underscore, and a read spells the key that way. The
# tree's shell formatter spaces a hyphen inside a subscript as an arithmetic
# minus, and `${COUNT[skip - junk]:-0}` then reads another key and prints 0
# (2027-01-01; the fixture test's summary legs pin it).
bump() {
  local key=${1//-/_}
  COUNT[${key}]=$((${COUNT[${key}]:-0} + 1))
}

# check_date <YYYY-MM-DD>: DATE_OK gets 1 for a real calendar date, else 0.
# Done in the shell because every file name is probed; a wrong date would
# otherwise silently move a document to another day.
check_date() {
  DATE_OK=0
  local y=${1:0:4} m=${1:5:2} d=${1:8:2} max
  local -a md=(31 28 31 30 31 30 31 31 30 31 30 31)
  [[ $1 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 0
  ((10#${m} >= 1 && 10#${m} <= 12)) || return 0
  max=${md[10#${m} - 1]}
  if ((10#${m} == 2 && 10#${y} % 4 == 0 && (10#${y} % 100 != 0 || 10#${y} % 400 == 0))); then
    max=29
  fi
  if ((10#${d} >= 1 && 10#${d} <= max)); then
    DATE_OK=1
  fi
  return 0
}

# cents_of <decimal amount>: CENTS gets round(amount * 100) ("" when malformed)
# so a receipt's "19.99" meets the transactions' integer minor units.
cents_of() {
  CENTS=""
  local a=${1#-} w f=""
  [[ ${a} =~ ^[0-9]+(\.[0-9]+)?$ ]] || return 0
  w=${a%%.*}
  if [[ ${a} == *.* ]]; then
    f=${a#*.}
  fi
  f="${f}000"
  f=${f:0:3}
  CENTS=$((10#${w} * 100 + (10#${f} + 5) / 10))
  return 0
}

# normalize_text <text>: NORM gets lowercase, umlauts folded to ASCII, every run
# of non-alphanumerics as one space, trimmed. Folded umlauts keep invoice numbers
# and issuer words comparable with bank data that drops the diacritics.
normalize_text() {
  local s=${1,,}
  s=${s//ä/a}
  s=${s//ö/o}
  s=${s//ü/u}
  s=${s//ß/ss}
  s=${s//é/e}
  s=${s//è/e}
  s=${s//ê/e}
  s=${s//á/a}
  s=${s//à/a}
  s=${s//â/a}
  s=${s//í/i}
  s=${s//ó/o}
  s=${s//ú/u}
  s=${s//ç/c}
  s=${s//ñ/n}
  s=${s//[^a-z0-9]/ }
  while [[ ${s} == *"  "* ]]; do
    s=${s//  / }
  done
  s=${s#"${s%%[! ]*}"}
  s=${s%"${s##*[! ]}"}
  NORM=${s}
  return 0
}

# ext_of <relpath>: EXT gets the lowercase extension without its dot; a name
# that is only a dot plus a suffix (.bashrc) counts as extension-less.
ext_of() {
  local b=${1##*/}
  EXT=""
  if [[ ${b} == ?*.* ]]; then
    EXT=${b##*.}
    EXT=${EXT,,}
  fi
  return 0
}

# split_tsv <line>: COLS gets the tab-separated fields, empty ones included. read(1)
# cannot do this: a tab is IFS whitespace, so read collapses "a<TAB><TAB>b" to two
# fields and shifts every column after an empty one.
split_tsv() {
  COLS=()
  local rest=$1
  while [[ ${rest} == *$'\t'* ]]; do
    COLS+=("${rest%%$'\t'*}")
    rest=${rest#*$'\t'}
  done
  COLS+=("${rest}")
  return 0
}

# tsv_rows <file> <column>...: prints the rows of a header TSV reduced to the
# named columns in the given order; a column a row may lack prints empty.
tsv_rows() {
  local file=$1
  shift
  local header c i found
  local -a idx=()
  IFS= read -r header <"${file}" || true
  header=${header%$'\r'}
  split_tsv "${header}"
  local -a h=("${COLS[@]}")
  for c in "$@"; do
    found=""
    for i in "${!h[@]}"; do
      if [[ ${h[${i}]} == "${c}" ]]; then
        found=${i}
      fi
    done
    [[ -n ${found} ]] || die "${file}: header lacks column '${c}'"
    idx+=("$((found + 1))")
  done
  awk -F'\t' -v OFS='\t' -v cols="${idx[*]}" '
    NR > 1 {
      gsub(/\r/, "")
      n = split(cols, w, " ")
      for (j = 1; j <= n; j++) printf "%s%s", $w[j], (j < n ? OFS : ORS)
    }' "${file}"
}

ASSET_DIRS=('/logo/' '/logos/' '/fonts/' '/document fonts/' '/assets/'
  '/public photos/' '/video_originals/')
# --asset-dirs adds the corpus's own asset folders to the generic list above,
# so no corpus name has to be written into this file.
if [[ -n ${ASSET_DIRS_OPTION} ]]; then
  IFS=',' read -r -a asset_dir_parts <<<"${ASSET_DIRS_OPTION}"
  for asset_dir in "${asset_dir_parts[@]}"; do
    asset_dir=${asset_dir#"${asset_dir%%[![:space:]]*}"}
    asset_dir=${asset_dir%"${asset_dir##*[![:space:]]}"}
    [[ -n ${asset_dir} ]] || continue
    ASSET_DIRS+=("/${asset_dir,,}/")
  done
  unset asset_dir_parts asset_dir
fi

# classify <relpath>: CLASS gets the triage class of a file. The rules are tried
# in the order of the spec and the first match wins, so a pdf under a font
# folder is a document while a font under a document folder is an asset.
classify() {
  local p=$1 b=${1##*/} ext d
  local low="/${p,,}" blow=${b,,}
  ext_of "${p}"
  ext=${EXT}
  CLASS=other
  if [[ ${low} == */__macosx/* || ${blow} == .ds_store || ${blow} == '~$'* ]]; then
    CLASS=junk
    return 0
  fi
  if [[ ${blow} == 'ssl zertifikat'*.zip ]]; then
    CLASS=secret
    return 0
  fi
  case ${ext} in
  # Key material is never handed to Paperless, whatever its folder says.
  pfx | p12 | kdbx | key | pem | keystore)
    CLASS=secret
    return 0
    ;;
  wav | aac | mp3 | m4a | m3u | mp4 | mov | avi)
    CLASS=media
    return 0
    ;;
  *) ;;
  esac
  if [[ ${low} == */.git/* || ${low} == */website/* ]]; then
    CLASS=web-source
    return 0
  fi
  case ${ext} in
  # Paperless takes no HTML: a saved page is printed to PDF by the staging step.
  scss | sh | js | sample | download | ts | go | py | html | htm)
    CLASS=web-source
    return 0
    ;;
  indd | ai | ttf | otf | woff | woff2 | svg | exe | dmg | iso | psd | indt | idml | wmf | emf | sketch | fig)
    CLASS=asset
    return 0
    ;;
  *) ;;
  esac
  for d in "${ASSET_DIRS[@]}"; do
    if [[ ${low} == *"${d}"* ]]; then
      case ${ext} in
      pdf | docx | xlsx) ;;
      *)
        CLASS=asset
        return 0
        ;;
      esac
    fi
  done
  # A picture that names itself a brand piece is an asset wherever it lies; a
  # scan of a paper does not call itself a logo, a banner or a cover.
  case ${ext} in
  jpg | jpeg | png | webp | gif | bmp | tif | tiff)
    if [[ ${blow} =~ (^|[^a-z])(logos?|banners?|icons?|covers?|profile[[:space:]_-]?picture)([^a-z]|$) ]]; then
      CLASS=asset
      return 0
    fi
    ;;
  *) ;;
  esac
  case ${ext} in
  # Containers are expanded by the staging step; their parts arrive later.
  zip | tar | gz | 7z | rar)
    CLASS=container
    return 0
    ;;
  sta | ofx | mt940 | qif | gpc | xls | xml | json | db | sqlite)
    CLASS=bank-data
    return 0
    ;;
  *) ;;
  esac
  if [[ ${ext} == csv && (${blow} == *transaction-history* || ${blow} == *statement* || ${blow} == *exported-activities* || ${blow} == *export*) ]]; then
    CLASS=bank-data
    return 0
  fi
  case ${ext} in
  pdf | jpg | jpeg | png | tif | tiff | gif | bmp | webp | heic | doc | docx | xlsx | ods | odt | ppt | pptx | rtf | txt | csv | md | eml)
    CLASS=document
    ;;
  *) ;;
  esac
  return 0
}

# ── verify pass (--verify) ────────────────────────────────────────────

declare -a V_ACTION=() V_DOCID=() V_CREATED=() V_TAGS=() V_PATH=()
declare -A TAG_NAME_BY_ID=()
VERIFY_RC=0

# load_verify_plan <file>: the UPLOAD, EXISTS (also EXISTS+tag and
# EXISTS(tagging failed)) and DUPLICATE lines that name a
# numeric document id are the verify targets. Title, type and correspondent
# may contain spaces, so every group runs up to the next separator and the
# greedy match takes the last one. Everything else a saved output carries
# (SKIP, LINK, FAILED, the "# " summary) and dry-run lines with doc=- name
# no document and are not verified.
load_verify_plan() {
  local line
  local re='^(UPLOAD|EXISTS|EXISTS\+tag|EXISTS\(tagging failed\)|DUPLICATE) ([0-9a-f]{12}) doc=([0-9]+) (.*) \| created=([^[:space:]]+) type=(.*) correspondent=(.*) tags=(.*) source_path=(.*)$'
  local act
  while IFS= read -r line || [[ -n ${line} ]]; do
    line=${line%$'\r'}
    [[ ${line} =~ ${re} ]] || continue
    # EXISTS+tag and EXISTS(tagging failed) are the archive pass's two forms
    # of an existing document; both are read back as EXISTS.
    act=${BASH_REMATCH[1]}
    act=${act%%+*}
    act=${act%%(*}
    V_ACTION+=("${act}")
    V_DOCID+=("${BASH_REMATCH[3]}")
    V_CREATED+=("${BASH_REMATCH[5]}")
    V_TAGS+=("${BASH_REMATCH[8]}")
    V_PATH+=("${BASH_REMATCH[9]}")
  done <"$1"
}

# load_tag_names: TAG_NAME_BY_ID maps every tag id of the listing to its name,
# one paged GET over /api/tags/; an id the listing does not know stays
# unmapped and is then compared as its number.
load_tag_names() {
  local page rows id name
  for ((page = 1; ; page++)); do
    api_call GET "/api/tags/?page_size=100&page=${page}"
    if [[ ${API_CODE} != 200 ]]; then
      body_snippet
      die "GET /api/tags/ -> HTTP ${API_CODE}: ${API_SNIPPET}"
    fi
    rows=$(jq -r '.results[]? | [(.id | tostring), (.name // "")] | @tsv' <<<"${API_BODY}")
    while IFS=$'\t' read -r id name; do
      [[ -n ${id} ]] || continue
      TAG_NAME_BY_ID["${id}"]=${name}
    done <<<"${rows}"
    if [[ $(jq -r '.next // ""' <<<"${API_BODY}") == "" ]]; then
      break
    fi
  done
}

# verify_pass: reads every planned document back and prints one line per
# reason (VERIFY-DIFF) or one VERIFY-OK, then the "# verify" summary. A
# document that cannot be read is counted as unreadable, never as a
# difference. GET requests only; the run exits 2 when a difference or an
# unreadable document was found, 0 otherwise.
verify_pass() {
  local i docid action name fid n_reasons live_val live_created doc_body
  local tags_file="${TMPDIR_RUN}/verify-tags"
  local -a planned_tags=()
  load_verify_plan "${VERIFY_PLAN}"
  if ((${#V_DOCID[@]} == 0)); then
    die "verify: no document line (UPLOAD, EXISTS or DUPLICATE with doc=<id>) in ${VERIFY_PLAN}"
  fi
  # The read-back talks to Paperless even when --dry-run is also given:
  # comparing with the server is the point of the mode.
  command -v curl >/dev/null || die "curl not found"
  [[ -r ${TOKEN_FILE} ]] || die "paperless token file not readable: ${TOKEN_FILE}"
  read_token
  log "verify: ${#V_DOCID[@]} planned document(s) in ${VERIFY_PLAN}"
  load_tag_names
  for i in "${!V_DOCID[@]}"; do
    docid=${V_DOCID[${i}]}
    action=${V_ACTION[${i}]}
    api_call GET "/api/documents/${docid}/?truncate_content=true"
    if [[ ${API_CODE} != 200 ]]; then
      bump unreadable
      printf 'VERIFY-UNREADABLE doc=%s\n' "${docid}"
      continue
    fi
    # The document is read from a snapshot: the source_path lookup below
    # overwrites API_BODY with its own answer.
    doc_body=${API_BODY}
    n_reasons=0
    # Every planned tag name must be among the document's tag names.
    : >"${tags_file}"
    while IFS= read -r id; do
      [[ -n ${id} ]] || continue
      name=${TAG_NAME_BY_ID["${id}"]:-}
      [[ -n ${name} ]] || name=${id}
      printf '%s\n' "${name}" >>"${tags_file}"
    done < <(jq -r '(.tags // [])[]?' <<<"${doc_body}")
    IFS=',' read -r -a planned_tags <<<"${V_TAGS[${i}]}"
    for name in "${planned_tags[@]}"; do
      [[ -n ${name} ]] || continue
      if ! grep -qFx -- "${name}" "${tags_file}"; then
        printf 'VERIFY-DIFF doc=%s tag-missing:%s\n' "${docid}" "${name}"
        n_reasons=$((n_reasons + 1))
      fi
    done
    # The source_path field must start with the planned path's first 40
    # characters; a DUPLICATE names no planned path of its own and is not
    # checked.
    if [[ ${action} == UPLOAD || ${action} == EXISTS ]]; then
      lookup_named custom_fields source_path
      fid=${NAME_ID}
      live_val=""
      if [[ -n ${fid} ]]; then
        live_val=$(jq -r --argjson f "${fid}" \
          '[(.custom_fields // [])[]? | select(.field == $f) | (.value // "")] | first // ""' \
          <<<"${doc_body}")
      fi
      if [[ -z ${live_val} ]]; then
        printf 'VERIFY-DIFF doc=%s no-source-path\n' "${docid}"
        n_reasons=$((n_reasons + 1))
      elif [[ ${live_val} != "${V_PATH[${i}]:0:40}"* ]]; then
        printf 'VERIFY-DIFF doc=%s source-path-differs\n' "${docid}"
        n_reasons=$((n_reasons + 1))
      fi
    fi
    # The created day must be the document's created day. The archive pass
    # sets that day for a document it uploads and leaves the day of a document
    # that existed before it, so a differing day on an existing document is a
    # note (VERIFY-NOTE), never a difference.
    live_created=$(jq -r '.created // ""' <<<"${doc_body}")
    if [[ ${live_created} != "${V_CREATED[${i}]:0:10}"* ]]; then
      if [[ ${action} == UPLOAD ]]; then
        printf 'VERIFY-DIFF doc=%s created-differs:%s|%s\n' \
          "${docid}" "${live_created}" "${V_CREATED[${i}]}"
        n_reasons=$((n_reasons + 1))
      else
        printf 'VERIFY-NOTE doc=%s created-differs:%s|%s\n' \
          "${docid}" "${live_created}" "${V_CREATED[${i}]}"
        bump noted
      fi
    fi
    if ((n_reasons == 0)); then
      printf 'VERIFY-OK doc=%s\n' "${docid}"
      bump ok
    else
      bump differs
    fi
  done
  printf '# verify: planned=%s ok=%s differs=%s unreadable=%s notes=%s\n' \
    "${#V_DOCID[@]}" \
    "${COUNT[ok]:-0}" "${COUNT[differs]:-0}" "${COUNT[unreadable]:-0}" "${COUNT[noted]:-0}"
  if ((${COUNT[differs]:-0} > 0 || ${COUNT[unreadable]:-0} > 0)); then
    VERIFY_RC=2
  fi
  return 0
}

if [[ -n ${VERIFY_PLAN} ]]; then
  verify_pass
  exit "${VERIFY_RC}"
fi

# ── corpus index ───────────────────────────────────────────────────────────

# The tree is walked once in byte order (LC_ALL=C) so the plan never depends on
# the locale and the same tree always yields the same sequence. The list goes
# to a file because it is read twice: by the hashing and by the plan itself.
(cd "${ROOT}" && find . -type f -print0 | LC_ALL=C sort -z) >"${TMPDIR_RUN}/files0" ||
  warn "find reported errors above; continuing with the files that were listed"
mapfile -d '' -t RAW_FILES <"${TMPDIR_RUN}/files0"
((${#RAW_FILES[@]})) || die "no files under --root ${ROOT}"
FILES=("${RAW_FILES[@]#./}")

declare -A SHA_OF_PATH=() PATHS_OF_SHA=()

# One sha256sum per block of files instead of one per file: every file of the
# tree is hashed, not only the planned ones, because source_path must list the
# byte-identical twins wherever they sit.
hash_rc=0
(cd "${ROOT}" && printf '%s\0' "${RAW_FILES[@]}" | xargs -0 -r -n 200 sha256sum --zero) \
  >"${TMPDIR_RUN}/sha0" 2>"${TMPDIR_RUN}/sha.err" || hash_rc=$?
while IFS= read -r -d '' rec; do
  sha=${rec:0:64}
  p=${rec:66}
  p=${p#./}
  SHA_OF_PATH[${p}]=${sha}
  PATHS_OF_SHA[${sha}]+="${p}"$'\n'
done <"${TMPDIR_RUN}/sha0"
if ((hash_rc != 0)); then
  warn "some files could not be hashed and are listed as SKIP-unreadable:"
  head -n 5 "${TMPDIR_RUN}/sha.err" >&2
fi

# ── state file ─────────────────────────────────────────────────────────────

declare -A STATE_ID=()
if [[ -r ${STATE} ]]; then
  while IFS= read -r line || [[ -n ${line} ]]; do
    split_tsv "${line}"
    sha=${COLS[0]}
    docid=${COLS[1]:-}
    [[ -n ${sha} ]] || continue
    if [[ ! ${sha} =~ ^[0-9a-f]{64}$ || ! ${docid} =~ ^[0-9]+$ ]]; then
      if [[ ${sha} != sha256 ]]; then
        warn "ignoring malformed state line: ${sha}"
      fi
      continue
    fi
    STATE_ID[${sha}]=${docid}
  done <"${STATE}"
  log "state: ${#STATE_ID[@]} known checksums from ${STATE}"
else
  log "state file does not exist yet, starting empty: ${STATE}"
fi

declare -A UPLOADED_THIS_RUN=()

# record_state <sha> <docid> <origin>: remembers a lookup result for the rest
# of the run and appends it to the state file unless the file already had it.
record_state() {
  local known=0
  [[ -n ${STATE_ID[$1]+x} ]] && known=1
  STATE_ID[$1]=$2
  if ((DRY_RUN == 0)) && ((known == 0)); then
    printf '%s\t%s\t%s\n' "$1" "$2" "$3" >>"${STATE}"
  fi
  return 0
}

# ── metadata TSV ───────────────────────────────────────────────────────────

declare -A META_KIND=() META_SHA=() META_DATE=() META_ISSUER=() META_AMOUNT=() META_CUR=()
declare -A META_INVNO=() META_TITLE=() META_ENTITY=() META_STAG=()

if [[ -n ${METADATA} ]]; then
  line=""
  first=1
  # Positional order when there is no header: path sha256 kind doc_date issuer
  # recipient amount currency invoice_no title notes entity source_tag.
  midx=(0 1 2 3 4 5 6 7 8 9 10 11 12)
  while IFS= read -r line || [[ -n ${line} ]]; do
    line=${line%$'\r'}
    [[ -n ${line} ]] || continue
    split_tsv "${line}"
    cols=("${COLS[@]}")
    # A header is recognised by a known column name in its first field, not
    # only by "path", so the columns may be in any order.
    is_header=0
    case ${cols[0]} in
    path | sha256 | kind | doc_date | issuer | recipient | amount | currency | invoice_no | title | notes | entity | source_tag) is_header=1 ;;
    *) ;;
    esac
    if ((first)); then
      first=0
      if ((is_header)); then
        # A header names the columns; the row order is then free. Columns the
        # script does not read (recipient, notes, source_tag) may be absent,
        # which an index past the last column expresses as an empty value.
        midx=()
        for c in path sha256 kind doc_date issuer recipient amount currency invoice_no title notes entity source_tag; do
          found=""
          for i in "${!cols[@]}"; do
            if [[ ${cols[${i}]} == "${c}" ]]; then
              found=${i}
            fi
          done
          case ${c} in
          recipient | notes | source_tag) ;;
          *) [[ -n ${found} ]] || die "${METADATA}: header lacks column '${c}'" ;;
          esac
          midx+=("${found:-999}")
        done
        continue
      fi
    fi
    p=${cols[${midx[0]}]:-}
    [[ -n ${p} ]] || continue
    p=${p#./}
    META_SHA[${p}]=${cols[${midx[1]}]:-}
    META_KIND[${p}]=${cols[${midx[2]}]:-}
    META_DATE[${p}]=${cols[${midx[3]}]:-}
    META_ISSUER[${p}]=${cols[${midx[4]}]:-}
    META_AMOUNT[${p}]=${cols[${midx[6]}]:-}
    META_CUR[${p}]=${cols[${midx[7]}]:-}
    META_INVNO[${p}]=${cols[${midx[8]}]:-}
    META_TITLE[${p}]=${cols[${midx[9]}]:-}
    META_ENTITY[${p}]=${cols[${midx[11]}]:-}
    META_STAG[${p}]=${cols[${midx[12]}]:-}
  done <"${METADATA}"
  log "metadata: ${#META_KIND[@]} rows from ${METADATA}"
fi

# ── derived metadata ───────────────────────────────────────────────────────

D_KIND=other
D_TITLE=""
D_CREATED=""
D_TYPE=""
D_ISSUER=""
D_DATE=""
D_AMOUNT=""
D_CUR=""
D_INVNO=""
# The document's calendar day from the row or the file name (never mtime):
# what created is built from when there is a real date, and what the link
# pass uses, so a receipt dated only in its file name can still be matched.
D_DATE_EFF=""
D_AMEX=0
D_TAGS_CSV=""
D_TAG_NAMES=()
D_SOURCE_PATH=""
D_CORR_DISPLAY=""
D_CORR_ID=""
D_TYPE_ID=""
D_TAG_IDS_CSV=""
FIELD_SOURCE=""
VERIFY_OK=0
VERIFY_MSG=""
DATE_OK=0

add_tag() {
  local name=$1 t
  # Paperless caps a tag name at 128 characters; a long folder name must not
  # stop the archive, so the derived name is cut by code point like titles.
  if ((${#name} > 128)); then
    name=$(jq -rn --arg t "${name}" '$t[0:128]')
  fi
  for t in "${D_TAG_NAMES[@]}"; do
    if [[ ${t,,} == "${name,,}" ]]; then
      return 0
    fi
  done
  D_TAG_NAMES+=("${name}")
  D_TAGS_CSV+="${D_TAGS_CSV:+,}${name}"
  return 0
}

# derive_meta <relpath> <sha>: fills the D_* globals with the planned metadata
# (names, not ids): every value comes from the metadata row when present and
# from the path otherwise, so a row-less file is still archived deterministically.
derive_meta() {
  local p=$1 sha=$2 b=${1##*/} entity low
  D_KIND=${META_KIND[${p}]:-}
  case ${D_KIND} in
  receipt | invoice | statement | contract | tax | legal | letter | spreadsheet | text | other) ;;
  *)
    if [[ -n ${D_KIND} ]]; then
      warn "unknown kind '${D_KIND}' for ${p}, treated as other"
    fi
    D_KIND=other
    ;;
  esac
  D_DATE=${META_DATE[${p}]:-}
  if [[ -n ${D_DATE} ]]; then
    check_date "${D_DATE}"
    if ((DATE_OK == 0)); then
      warn "doc_date '${D_DATE}' for ${p} is not a calendar date, ignored"
      D_DATE=""
    fi
  fi
  D_ISSUER=${META_ISSUER[${p}]:-}
  D_AMOUNT=${META_AMOUNT[${p}]:-}
  D_CUR=${META_CUR[${p}]:-}
  D_INVNO=${META_INVNO[${p}]:-}
  low=${p,,}
  D_AMEX=0
  if [[ ${low} == *amex* || ${low} == *"american express"* ]]; then
    D_AMEX=1
  fi
  D_TITLE=${META_TITLE[${p}]:-}
  if [[ -z ${D_TITLE} ]]; then
    D_TITLE=${b}
    if [[ ${D_TITLE} == ?*.* ]]; then
      D_TITLE=${D_TITLE%.*}
    fi
    D_TITLE=${D_TITLE//_/ }
    while [[ ${D_TITLE} == *"  "* ]]; do
      D_TITLE=${D_TITLE//  / }
    done
    D_TITLE=${D_TITLE#"${D_TITLE%%[! ]*}"}
    D_TITLE=${D_TITLE%"${D_TITLE##*[! ]}"}
    # A name made of underscores alone yields no title; the file name is then
    # the better fallback than an empty one, which Paperless would fill itself.
    [[ -n ${D_TITLE} ]] || D_TITLE=${b}
  fi
  if ((${#D_TITLE} > 128)); then
    # jq cuts by code point, not by byte, whatever the locale of the host.
    D_TITLE=$(jq -rn --arg t "${D_TITLE}" '$t[0:128]')
  fi
  derive_created "${p}" "${b}"
  case ${D_KIND} in
  receipt) D_TYPE=Receipt ;;
  invoice) D_TYPE=Invoice ;;
  statement) D_TYPE="Bank Statement" ;;
  contract) D_TYPE=Contract ;;
  tax) D_TYPE="Tax Document" ;;
  letter) D_TYPE=Letter ;;
  *) D_TYPE="" ;;
  esac
  D_TAG_NAMES=()
  D_TAGS_CSV=""
  add_tag "${META_STAG[${p}]:-${SOURCE_TAG}}"
  # The entity tag: a metadata row is the operator's word, and its empty entity
  # column means no entity (a file of the root); only a file without a row
  # takes the first folder of its path.
  entity=${META_ENTITY[${p}]:-}
  if [[ ! -v META_ENTITY[${p}] && ${p} == */* ]]; then
    entity=${p%%/*}
  fi
  if [[ -n ${entity} ]]; then
    add_tag "${entity}"
  fi
  if ((D_AMEX)); then
    add_tag amex
  fi
  D_SOURCE_PATH=${PATHS_OF_SHA[${sha}]}
  D_SOURCE_PATH=${D_SOURCE_PATH%$'\n'}
  D_SOURCE_PATH=${D_SOURCE_PATH//$'\n'/ ; }
  if [[ -n ${META_SHA[${p}]:-} && ${META_SHA[${p}]} != "${sha}" ]]; then
    warn "metadata sha256 for ${p} differs from the file; the file's checksum is used"
  fi
  return 0
}

# derive_created <relpath> <basename>: D_CREATED gets the document date at noon
# with the summer or winter offset (April to September is summer time), from
# the metadata, else the first date in the file name, else the modification date.
derive_created() {
  local p=$1 b=$2 d=${D_DATE} tz m
  if [[ -z ${d} ]]; then
    # One alternation so the leftmost date of either spelling wins.
    if [[ ${b} =~ ([0-9]{4}[-_][0-9]{2}[-_][0-9]{2})|([0-9]{2}\.[0-9]{2}\.[0-9]{4}) ]]; then
      m=${BASH_REMATCH[0]}
      if [[ ${m} == *.* ]]; then
        d="${m:6:4}-${m:3:2}-${m:0:2}"
      else
        d=${m//_/-}
      fi
      check_date "${d}"
      if ((DATE_OK == 0)); then
        warn "date in file name ignored, not a calendar date: ${b}"
        d=""
      fi
    fi
  fi
  D_DATE_EFF=${d}
  if [[ -z ${d} ]]; then
    d=$(date -r "${ROOT}/${p}" +%F)
  fi
  case ${d:5:2} in
  04 | 05 | 06 | 07 | 08 | 09) tz=+02:00 ;;
  *) tz=+01:00 ;;
  esac
  D_CREATED="${d}T12:00:00${tz}"
  return 0
}

# print_doc_line <action> <sha> <docid or ->
print_doc_line() {
  printf '%s %s doc=%s %s | created=%s type=%s correspondent=%s tags=%s source_path=%s\n' \
    "$1" "${2:0:12}" "$3" "${D_TITLE}" "${D_CREATED}" "${D_TYPE:--}" "${D_CORR_DISPLAY:--}" \
    "${D_TAGS_CSV}" "${D_SOURCE_PATH}"
}

# resolve_ids (write runs only): turns the planned names into ids. Tags and the
# source_path field are created when missing; correspondents only on request;
# document types never.
resolve_ids() {
  local name
  ensure_named custom_fields source_path '{"data_type":"longtext"}'
  FIELD_SOURCE=${NAME_ID}
  UP_TAG_IDS=()
  for name in "${D_TAG_NAMES[@]}"; do
    ensure_named tags "${name}" '{"matching_algorithm":0,"is_inbox_tag":false}'
    UP_TAG_IDS+=("${NAME_ID}")
  done
  D_TAG_IDS_CSV=""
  for name in "${UP_TAG_IDS[@]}"; do
    D_TAG_IDS_CSV+="${D_TAG_IDS_CSV:+,}${name}"
  done
  D_CORR_ID=""
  if [[ -n ${D_ISSUER} ]]; then
    if ((CREATE_CORRESPONDENTS)); then
      ensure_named correspondents "${D_ISSUER}"
    else
      lookup_named correspondents "${D_ISSUER}"
    fi
    D_CORR_ID=${NAME_ID}
  fi
  D_TYPE_ID=""
  if [[ -n ${D_TYPE} ]]; then
    lookup_named document_types "${D_TYPE}"
    D_TYPE_ID=${NAME_ID}
  fi
  return 0
}

# verify_uploaded <docid>: VERIFY_OK gets 1 when the stored document carries every
# planned tag and the planned source_path, i.e. the consumption kept the metadata.
verify_uploaded() {
  VERIFY_OK=0
  VERIFY_MSG=""
  api_call GET "/api/documents/${1}/?truncate_content=true"
  if [[ ${API_CODE} != 200 ]]; then
    VERIFY_MSG="read back -> HTTP ${API_CODE}"
    return 0
  fi
  VERIFY_MSG=$(jq -r --argjson tags "[${D_TAG_IDS_CSV}]" --argjson fid "${FIELD_SOURCE}" --arg val "${D_SOURCE_PATH}" '
    (.tags // []) as $t
    | ([$tags[] | . as $x | select($t | index($x) | not)] | length) as $missing
    | ([(.custom_fields // [])[] | select(.field == $fid and .value == $val)] | length) as $field
    | if $missing == 0 and $field > 0 then "" else "\($missing) planned tag(s) missing, source_path present \($field)x" end' <<<"${API_BODY}")
  if [[ -z ${VERIFY_MSG} ]]; then
    VERIFY_OK=1
  fi
  return 0
}

# ── archive pass ───────────────────────────────────────────────────────────

declare -a FAILED_ITEMS=()
declare -A OTHER_EXT=()
# Uploads of this run: done, or merely planned in a dry run; the limit counts both.
N_UPLOADS=0

# Receipts and invoices are the link pass's input; the archive pass remembers
# them with their metadata so the second pass needs no second walk.
declare -a ELIG_SHA=() ELIG_PATH=() ELIG_TITLE=() ELIG_AMOUNT=() ELIG_CUR=() ELIG_DATE=() ELIG_INVNO=() ELIG_ISSUER=() ELIG_AMEX=()
remember_eligible() {
  if ((LINK)) && { [[ ${D_KIND} == receipt ]] || [[ ${D_KIND} == invoice ]]; }; then
    ELIG_SHA+=("${sha}")
    ELIG_PATH+=("${p}")
    ELIG_TITLE+=("${D_TITLE}")
    ELIG_AMOUNT+=("${D_AMOUNT}")
    ELIG_CUR+=("${D_CUR}")
    ELIG_DATE+=("${D_DATE_EFF}")
    ELIG_INVNO+=("${D_INVNO}")
    ELIG_ISSUER+=("${D_ISSUER}")
    ELIG_AMEX+=("${D_AMEX}")
  fi
  return 0
}

log "plan: ${#FILES[@]} files under ${ROOT}${ONLY:+ below ${ONLY}}"
for p in "${FILES[@]}"; do
  if [[ -n ${ONLY} && ${p} != "${ONLY}"* ]]; then
    continue
  fi
  bump planned
  sha=${SHA_OF_PATH[${p}]:-}
  if [[ -z ${sha} ]]; then
    bump skip-unreadable
    printf 'SKIP-unreadable - %s\n' "${p}"
    continue
  fi
  classify "${p}"
  # A metadata row with kind "skip" is the operator's explicit word that a
  # file is no document (a picture no rule names, a note to oneself).
  if [[ ${CLASS} == document && ${META_KIND[${p}]:-} == skip ]]; then
    CLASS=skipped
  fi
  if [[ ${CLASS} != document ]]; then
    bump "skip-${CLASS}"
    if [[ ${CLASS} == other ]]; then
      # The extension tells the staging step which converter is missing; an
      # extension-less name is counted under "(none)" (an empty key would be
      # an invalid associative-array subscript).
      ext_key=${EXT:-none}
      OTHER_EXT[${ext_key}]=$((${OTHER_EXT[${ext_key}]:-0} + 1))
      printf 'SKIP-other %s %s (%s)\n' "${sha:0:12}" "${p}" "${ext_key}"
    else
      printf 'SKIP-%s %s %s\n' "${CLASS}" "${sha:0:12}" "${p}"
    fi
    continue
  fi
  bump document
  derive_meta "${p}" "${sha}"
  D_CORR_DISPLAY=${D_ISSUER}
  docid=${STATE_ID[${sha}]:-}
  if [[ -z ${docid} ]] && ((LIMIT > 0 && N_UPLOADS >= LIMIT)); then
    # The limit counts uploads only. Files the state file already knows are
    # still reported as EXISTS; files that would need a Paperless lookup or an
    # upload wait for the next run, so a limited run stays small.
    bump skip-limit
    print_doc_line SKIP-limit "${sha}" -
    continue
  fi
  if [[ -z ${docid} && ${DRY_RUN} == 0 ]]; then
    find_doc_by_sha "${sha}"
    if [[ -n ${FIND_ID} ]]; then
      docid=${FIND_ID}
      record_state "${sha}" "${docid}" existing
    fi
  fi
  if [[ -n ${docid} ]]; then
    action=EXISTS
    bump exists
    if ((TAG_EXISTING && DRY_RUN == 1)); then
      # The plan names the write; whether the document already carries the
      # tags can only be learned from Paperless, which a dry run does not ask.
      action=EXISTS+tag
    fi
    if ((TAG_EXISTING && DRY_RUN == 0)); then
      resolve_ids
      UP_CF=$(cf_json "${FIELD_SOURCE}" "${D_SOURCE_PATH}")
      patch_document "${docid}" "${D_TAG_IDS_CSV}" "${UP_CF}"
      case ${PATCH_RC} in
      0)
        bump tagged
        log "tagged ${p} (document ${docid})"
        ;;
      2) bump converged ;;
      *)
        bump failed
        FAILED_ITEMS+=("${p}: tagging document ${docid} failed")
        action="EXISTS(tagging failed)"
        ;;
      esac
    fi
    print_doc_line "${action}" "${sha}" "${docid}"
    remember_eligible
    continue
  fi
  if ((DRY_RUN)); then
    bump upload
    print_doc_line UPLOAD "${sha}" -
    # A write run learns from the state, after the first upload, that the next
    # path with the same bytes is the same document; the plan records that now,
    # so the second twin is reported as EXISTS and the limit counts it once.
    STATE_ID[${sha}]=-
    N_UPLOADS=$((N_UPLOADS + 1))
    remember_eligible
    continue
  fi
  resolve_ids
  if [[ -n ${D_CORR_ID} ]]; then
    D_CORR_DISPLAY=${D_ISSUER}
  else
    D_CORR_DISPLAY="-"
  fi
  UP_CF=$(jq -cn --arg k "${FIELD_SOURCE}" --arg v "${D_SOURCE_PATH}" '{($k): $v}')
  upload_document "${ROOT}/${p}" "${D_TITLE}" "${D_CREATED}" "${D_CORR_ID}" "${D_TYPE_ID}"
  case ${UPLOAD_KIND} in
  ok)
    docid=${UPLOAD_ID}
    record_state "${sha}" "${docid}" uploaded
    UPLOADED_THIS_RUN[${sha}]=1
    N_UPLOADS=$((N_UPLOADS + 1))
    verify_uploaded "${docid}"
    if ((VERIFY_OK)); then
      bump upload
      log "uploaded ${p} -> document ${docid}"
      print_doc_line UPLOAD "${sha}" "${docid}"
      remember_eligible
    else
      bump failed
      FAILED_ITEMS+=("${p}: document ${docid} lacks planned metadata after upload (${VERIFY_MSG})")
      log "verification of document ${docid} failed: ${VERIFY_MSG}"
      print_doc_line FAILED "${sha}" "${docid}"
    fi
    ;;
  duplicate)
    # Paperless already has these bytes (possibly in its trash); the id is as
    # good as a checksum hit and a retry would only fail the same way.
    docid=${UPLOAD_ID}
    record_state "${sha}" "${docid}" existing
    bump duplicate
    log "duplicate of document ${docid}: ${p}"
    print_doc_line DUPLICATE "${sha}" "${docid}"
    remember_eligible
    ;;
  *)
    bump failed
    FAILED_ITEMS+=("${p}: upload failed (${UPLOAD_MSG})")
    log "upload failed for ${p}: ${UPLOAD_MSG}"
    print_doc_line FAILED "${sha}" -
    ;;
  esac
  if ((N_UPLOADS % 25 == 0 && N_UPLOADS > 0)); then
    n_exists=${COUNT[exists]:-0}
    n_failed=${COUNT[failed]:-0}
    log "progress: uploaded=${N_UPLOADS} exists=${n_exists} failed=${n_failed}"
  fi
done

# ── link pass ──────────────────────────────────────────────────────────────

declare -a TX_ID=() TX_PROVIDER=() TX_BALANCE=() TX_ABS_CENTS=() TX_TS=() TX_REFDESC=() TX_TEXT=()
declare -A TX_BY_AMOUNT=() TX_BY_WISE=() TX_IDX_BY_REF=() TX_DAY=()
TX_DAY_VALUE=""
REF_ID=""
MATCH_HOW=""
MATCH_TX=""
MATCH_REASON=""
CENTS=""
NORM=""

# reference_id_of <tx index>: REF_ID gets the id bank-sync and the journal
# compare: Wise rows lose their leading transfer- / TRANSFER-.
reference_id_of() {
  REF_ID=${TX_ID[$1]}
  if [[ ${TX_PROVIDER[$1],,} == wise && ${REF_ID,,} == transfer-* ]]; then
    REF_ID=${REF_ID:9}
  fi
  return 0
}

# tx_day <tx index>: TX_DAY_VALUE gets the transaction's calendar date (local
# time). Converted on first use and cached: only the few rows that are ever
# candidates for a receipt pay for the date(1) call.
tx_day() {
  local i=$1 d=""
  if [[ -z ${TX_DAY[${i}]+x} ]]; then
    if [[ -n ${TX_TS[${i}]} ]]; then
      d=$(date -d "${TX_TS[${i}]}" +%F 2>/dev/null) || d=""
    fi
    TX_DAY[${i}]=${d}
  fi
  TX_DAY_VALUE=${TX_DAY[${i}]}
  return 0
}

load_transactions() {
  local line id provider balance amount currency desc ref merchant ts i
  TX_EXCLUDED=0
  while IFS= read -r line || [[ -n ${line} ]]; do
    split_tsv "${line}"
    id=${COLS[0]}
    provider=${COLS[1]:-}
    balance=${COLS[2]:-}
    amount=${COLS[3]:-}
    currency=${COLS[4]:-}
    desc=${COLS[5]:-}
    ref=${COLS[6]:-}
    merchant=${COLS[7]:-}
    ts=${COLS[8]:-}
    [[ -n ${id} ]] || continue
    # A fee, a conversion, a direct debit or a bank-detail check is no purchase:
    # it never carries a receipt, and its text names the transfer it belongs
    # to, so keeping it would make that transfer's receipt ambiguous.
    if [[ ${id,,} == fee-* || ${id,,} == balance-* || ${id,,} == direct_debit* || ${id,,} == bank_details* ]]; then
      TX_EXCLUDED=$((TX_EXCLUDED + 1))
      continue
    fi
    i=${#TX_ID[@]}
    TX_ID+=("${id}")
    TX_PROVIDER+=("${provider}")
    TX_BALANCE+=("${balance}")
    TX_TS+=("${ts}")
    TX_ABS_CENTS+=("")
    if [[ ${amount} =~ ^-?[0-9]+$ ]]; then
      TX_ABS_CENTS[i]=${amount#-}
      TX_BY_AMOUNT["${currency}|${TX_ABS_CENTS[i]}"]+="${i}"$'\n'
    else
      warn "transaction ${id}: amount_value '${amount}' is not an integer, excluded from amount matching"
    fi
    reference_id_of "${i}"
    TX_IDX_BY_REF["${provider}|${REF_ID}"]=${i}
    if [[ ${provider,,} == wise ]]; then
      TX_BY_WISE[${REF_ID}]+="${i}"$'\n'
    fi
    normalize_text "${ref} ${desc}"
    TX_REFDESC[i]=${NORM}
    normalize_text "${desc} ${merchant} ${ref}"
    TX_TEXT[i]=${NORM}
  done <"${TMPDIR_RUN}/tx.tsv"
  log "transactions: ${#TX_ID[@]} rows from ${TX} (${TX_EXCLUDED} fee, balance, direct-debit and bank-detail rows left out of the matching)"
}

# match_receipt <eligible index>: MATCH_HOW gets the strategy that linked
# (MATCH_TX = transaction index) or "" with MATCH_REASON saying why not.
match_receipt() {
  local n=$1 p=${ELIG_PATH[$1]} amount=${ELIG_AMOUNT[$1]} cur=${ELIG_CUR[$1]} date=${ELIG_DATE[$1]}
  local inv=${ELIG_INVNO[$1]} issuer=${ELIG_ISSUER[$1]} cents
  local norm needle t h digits list lo hi d word alnum
  local -a hits=() keep=() cands=() named=() words=()
  MATCH_HOW=""
  MATCH_TX=""
  MATCH_REASON=""
  cents_of "${amount}"
  cents=${CENTS}

  # 1. reference: the invoice number as WHOLE contiguous words inside the
  #    transaction's reference + description. A substring test would let
  #    "3987" match inside "93987722", which produced a false link once.
  if [[ -n ${inv} ]]; then
    normalize_text "${inv}"
    norm=${NORM}
    alnum=${norm// /}
    # Short invoice numbers are not distinctive enough to be evidence.
    if ((${#alnum} >= 8)); then
      hits=()
      needle=" ${norm} "
      for t in "${!TX_ID[@]}"; do
        if [[ " ${TX_REFDESC[${t}]} " == *"${needle}"* ]]; then
          hits+=("${t}")
        fi
      done
      if ((${#hits[@]} == 1)); then
        MATCH_HOW=reference
        MATCH_TX=${hits[0]}
        return 0
      fi
      if ((${#hits[@]} > 1)); then
        keep=()
        if [[ -n ${cents} ]]; then
          for h in "${hits[@]}"; do
            if [[ -n ${TX_ABS_CENTS[${h}]} ]] && ((10#${TX_ABS_CENTS[${h}]} == 10#${cents})); then
              keep+=("${h}")
            fi
          done
        fi
        if ((${#keep[@]} == 1)); then
          MATCH_HOW=reference+amount
          MATCH_TX=${keep[0]}
          return 0
        fi
        # n is the set that stayed tied after the last narrowing; when the
        # amount removed everything, the reference matches are what tied.
        if ((${#keep[@]} >= 2)); then
          MATCH_REASON="ambiguous(${#keep[@]})"
        else
          MATCH_REASON="ambiguous(${#hits[@]})"
        fi
        return 0
      fi
    fi
  fi

  # 2. anchored-id: the export names attachments transfer__<id>__; the id is
  #    the Wise transfer id, leading zeros aside.
  if [[ ${p,,} =~ transfer__([0-9]+)__ ]]; then
    digits=$((10#${BASH_REMATCH[1]}))
    list=${TX_BY_WISE[${digits}]:-}
    if [[ -n ${list} ]]; then
      list=${list%$'\n'}
      mapfile -t hits <<<"${list}"
      if ((${#hits[@]} == 1)); then
        MATCH_HOW=anchored-id
        MATCH_TX=${hits[0]}
        return 0
      fi
      MATCH_REASON="ambiguous(${#hits[@]})"
      return 0
    fi
  fi

  # 3. amount+date: same currency and absolute amount inside a window that
  #    allows for booking delays; fee and balance rows are never receipts.
  if [[ -z ${cents} ]]; then
    if [[ -n ${amount} ]]; then
      warn "amount '${amount}' for ${p} is not a decimal, treated as missing"
    fi
    MATCH_REASON=no-amount
    return 0
  fi
  if [[ -z ${date} ]]; then
    MATCH_REASON=no-date
    return 0
  fi
  list=${TX_BY_AMOUNT["${cur}|${cents}"]:-}
  if [[ -z ${list} ]]; then
    MATCH_REASON=no-candidate
    return 0
  fi
  lo=$(date -d "${date} -3 days" +%F)
  hi=$(date -d "${date} +7 days" +%F)
  list=${list%$'\n'}
  mapfile -t hits <<<"${list}"
  cands=()
  for t in "${hits[@]}"; do
    tx_day "${t}"
    d=${TX_DAY_VALUE}
    # YYYY-MM-DD strings compare correctly as strings; [[ ]] has no >=.
    if [[ -z ${d} || ${d} < "${lo}" || ${d} > "${hi}" ]]; then
      continue
    fi
    case ${TX_ID[${t}],,} in
    fee-* | balance-* | direct_debit* | bank_details*) continue ;;
    *) ;;
    esac
    cands+=("${t}")
  done
  if ((${#cands[@]} == 1)); then
    MATCH_HOW="amount+date"
    MATCH_TX=${cands[0]}
    return 0
  fi
  if ((${#cands[@]} == 0)); then
    MATCH_REASON=no-candidate
    return 0
  fi
  normalize_text "${issuer}"
  read -r -a words <<<"${NORM}"
  named=()
  for t in "${cands[@]}"; do
    for word in "${words[@]}"; do
      # Whole word, letters only: an issuer word like "gmbh" or a 4-letter
      # stem must not match inside a longer word of the transaction text.
      if [[ ${word} =~ ^[a-z]{4,}$ && " ${TX_TEXT[${t}]} " == *" ${word} "* ]]; then
        named+=("${t}")
        break
      fi
    done
  done
  if ((${#named[@]} == 1)); then
    MATCH_HOW="amount+date+name"
    MATCH_TX=${named[0]}
    return 0
  fi
  if ((${#named[@]} >= 2)); then
    MATCH_REASON="ambiguous(${#named[@]})"
  else
    MATCH_REASON="ambiguous(${#cands[@]})"
  fi
  return 0
}

# write_unmatched_tsv <file>: the unmatched-receipts TSV, header included;
# used for an explicit --unmatched-out and for the default file under the
# state home.
write_unmatched_tsv() {
  local row
  {
    printf 'sha256\tdocument_id\treason\tdoc_date\tamount\tcurrency\trelpath\n'
    for row in "${UNMATCHED_ROWS[@]}"; do
      printf '%s\n' "${row}"
    done
  } >"$1"
}

declare -a LINK_ROWS=() UNMATCHED_ROWS=()
FIELD_RECEIPT=""
FIELD_TXURL=""
TAG_BS=""
TAG_UNMATCHED=""
if ((LINK)); then
  # The rows go through a file rather than a process substitution so that a
  # failing column check stops the run before any link is planned.
  tsv_rows "${TX}" id provider balance_id amount_value amount_currency description reference merchant_name date >"${TMPDIR_RUN}/tx.tsv"
  load_transactions
  for n in "${!ELIG_SHA[@]}"; do
    sha=${ELIG_SHA[${n}]}
    p=${ELIG_PATH[${n}]}
    docid=${STATE_ID[${sha}]:-}
    if [[ -z ${docid} ]]; then
      if ((DRY_RUN == 0)); then
        log "no document id for ${p}, link pass skipped"
        continue
      fi
      docid=-
    fi
    current=""
    existing=""
    if ((DRY_RUN == 0)); then
      api_call GET "/api/documents/${docid}/?truncate_content=true"
      if [[ ${API_CODE} != 200 ]]; then
        warn "GET document ${docid} -> HTTP ${API_CODE}"
        FAILED_ITEMS+=("${p}: reading document ${docid} for linking failed")
        bump failed
        continue
      fi
      current=${API_BODY}
      if [[ -z ${FIELD_RECEIPT} ]]; then
        lookup_named custom_fields bank_sync_receipt
        FIELD_RECEIPT=${NAME_ID}
      fi
      if [[ -n ${FIELD_RECEIPT} ]]; then
        existing=$(jq -r --argjson f "${FIELD_RECEIPT}" '
          [(.custom_fields // [])[] | select(.field == $f) | .value | strings | select(length > 0)] | first // empty' <<<"${current}")
      fi
    fi
    if [[ -n ${existing} ]]; then
      # Already linked by an earlier run: reported with the key it carries,
      # never rewritten, even if today's data would pick another transaction.
      bump already-linked
      printf 'ALREADY-LINKED %s doc=%s %s\n' "${sha:0:12}" "${docid}" "${ELIG_TITLE[${n}]}"
      provider=${existing%%/*}
      refid=${existing#*/receipt/}
      ti=${TX_IDX_BY_REF["${provider}|${refid}"]:-}
      bal=""
      if [[ -n ${ti} ]]; then
        bal=${TX_BALANCE[${ti}]}
      fi
      LINK_ROWS+=("${sha}"$'\t'"${docid}"$'\t'"${provider}"$'\t'"${bal}"$'\t'"${refid}"$'\t'"${existing}"$'\t'"already-linked"$'\t'"${p}")
      continue
    fi
    match_receipt "${n}"
    if [[ -n ${MATCH_HOW} ]]; then
      ti=${MATCH_TX}
      provider=${TX_PROVIDER[${ti}]}
      reference_id_of "${ti}"
      key="${provider}/receipt/${REF_ID}"
      bump linked
      bump "how-${MATCH_HOW}"
      printf 'LINK how=%s %s doc=%s %s %s\n' "${MATCH_HOW}" "${sha:0:12}" "${docid}" "${key}" "${ELIG_TITLE[${n}]}"
      LINK_ROWS+=("${sha}"$'\t'"${docid}"$'\t'"${provider}"$'\t'"${TX_BALANCE[${ti}]}"$'\t'"${REF_ID}"$'\t'"${key}"$'\t'"${MATCH_HOW}"$'\t'"${p}")
      if ((DRY_RUN == 0)); then
        ensure_named tags bank-sync '{"matching_algorithm":0,"is_inbox_tag":false}'
        TAG_BS=${NAME_ID}
        ensure_named custom_fields bank_sync_receipt '{"data_type":"string"}'
        FIELD_RECEIPT=${NAME_ID}
        ensure_named custom_fields bank_sync_tx_url '{"data_type":"url"}'
        FIELD_TXURL=${NAME_ID}
        # Path components are percent-encoded so any transaction id yields a
        # valid URL; plain ids (digits, uuids, TRANSFER-n) survive unchanged.
        enc_tx=$(urlencode "${REF_ID}")
        enc_provider=$(urlencode "${provider}")
        enc_balance=$(urlencode "${TX_BALANCE[${ti}]}")
        txurl="${BANK_SYNC_URL%/}/transactions?tx=${enc_tx}&provider=${enc_provider}&balanceID=${enc_balance}"
        planned=$(cf_json "${FIELD_RECEIPT}" "${key}" "${FIELD_TXURL}" "${txurl}")
        patch_document "${docid}" "${TAG_BS}" "${planned}" "${current}"
        case ${PATCH_RC} in
        0) log "linked ${p} -> ${key}" ;;
        2) log "link of ${p} already present" ;;
        *)
          FAILED_ITEMS+=("${p}: linking to ${key} failed")
          bump failed
          ;;
        esac
      fi
      continue
    fi
    bump unmatched
    bump "why-${MATCH_REASON%%(*}"
    printf 'UNMATCHED reason=%s %s doc=%s %s\n' "${MATCH_REASON}" "${sha:0:12}" "${docid}" "${ELIG_TITLE[${n}]}"
    UNMATCHED_ROWS+=("${sha}"$'\t'"${docid}"$'\t'"${MATCH_REASON}"$'\t'"${ELIG_DATE[${n}]}"$'\t'"${ELIG_AMOUNT[${n}]}"$'\t'"${ELIG_CUR[${n}]}"$'\t'"${p}")
    if ((DRY_RUN == 0)); then
      ensure_named tags bank-sync '{"matching_algorithm":0,"is_inbox_tag":false}'
      TAG_BS=${NAME_ID}
      tags_csv=${TAG_BS}
      # An amex receipt is expected to stay unlinked here; it already carries
      # the amex tag and does not need the unmatched flag on top.
      if ((ELIG_AMEX[n] == 0)); then
        ensure_named tags bank-sync-unmatched '{"matching_algorithm":0,"is_inbox_tag":false}'
        TAG_UNMATCHED=${NAME_ID}
        tags_csv="${TAG_BS},${TAG_UNMATCHED}"
      fi
      patch_document "${docid}" "${tags_csv}" "[]" "${current}"
      case ${PATCH_RC} in
      0) log "marked unmatched ${p} (${MATCH_REASON})" ;;
      2) ;;
      *)
        FAILED_ITEMS+=("${p}: marking unmatched failed")
        bump failed
        ;;
      esac
    fi
  done
  if [[ -n ${LINKS_OUT} ]]; then
    {
      printf 'sha256\tdocument_id\tprovider\tbalance_id\treference_id\treceipt_key\thow\trelpath\n'
      for row in "${LINK_ROWS[@]}"; do
        printf '%s\n' "${row}"
      done
    } >"${LINKS_OUT}"
    n_linked=${COUNT[linked]:-0}
    n_already=${COUNT[already_linked]:-0}
    log "links written to ${LINKS_OUT} (${n_linked} new, ${n_already} already linked)"
  fi
  if [[ -n ${UNMATCHED_OUT} ]]; then
    write_unmatched_tsv "${UNMATCHED_OUT}"
    n_unmatched=${COUNT[unmatched]:-0}
    log "unmatched receipts written to ${UNMATCHED_OUT} (${n_unmatched})"
  elif ((DRY_RUN == 0)); then
    # No --unmatched-out: the report goes to the state home so the operator
    # finds it without re-running anything. A location that cannot be written
    # is a warning, never a failed run.
    unmatched_stamp=$(date -u +%Y%m%dT%H%M%SZ)
    unmatched_dir="${XDG_STATE_HOME:-${HOME}/.local/state}/archive-corpus-tree"
    UNMATCHED_DEFAULT_OUT="${unmatched_dir}/unmatched-${unmatched_stamp}.tsv"
    if mkdir -p -- "${unmatched_dir}" 2>/dev/null; then
      if write_unmatched_tsv "${UNMATCHED_DEFAULT_OUT}"; then
        n_unmatched=${COUNT[unmatched]:-0}
        log "unmatched receipts written to ${UNMATCHED_DEFAULT_OUT} (${n_unmatched})"
      else
        warn "cannot write ${UNMATCHED_DEFAULT_OUT}"
        UNMATCHED_DEFAULT_OUT=""
      fi
    else
      warn "cannot create ${unmatched_dir}; the unmatched receipts are only in this log"
      UNMATCHED_DEFAULT_OUT=""
    fi
  fi
fi

# ── statement ledger ───────────────────────────────────────────────────────

UPLOADED_AT=$(date -u +'%Y-%m-%d %H:%M:%S+00:00')
LEDGER_RC=0

# ledger_statement <provider> <balance> <window start> <window end> <currency>
# <sha> <docid> <dup 0|1> <filename>: one read-write open per statement, with
# a busy timeout, so a concurrent bank-sync write delays this insert instead of
# failing it. The outcome goes to LEDGER_RC for the caller to judge.
ledger_statement() {
  LEDGER_RC=0
  local q_provider q_balance q_ws q_we q_cur q_sha q_fname q_at
  q_provider=$(sql_quote "$1")
  q_balance=$(sql_quote "$2")
  q_ws=$(sql_quote "$3")
  q_we=$(sql_quote "$4")
  q_cur=$(sql_quote "$5")
  q_sha=$(sql_quote "$6")
  q_fname=$(sql_quote "$9")
  q_at=$(sql_quote "${UPLOADED_AT}")
  sqlite3 -batch "${DB}" "PRAGMA busy_timeout=15000;
    INSERT OR IGNORE INTO paperless_uploads
      (provider, balance_id, window_start, window_end, currency, checksum,
       document_id, duplicate, filename, uploaded_at)
    VALUES (${q_provider}, ${q_balance}, ${q_ws}, ${q_we}, ${q_cur}, ${q_sha},
            $7, $8, ${q_fname}, ${q_at});" >/dev/null || LEDGER_RC=$?
  return 0
}

# ledger_time <date or timestamp>: the ledger stores full UTC timestamps, so a
# bare window date is completed the way the Qonto script does.
ledger_time() {
  if [[ $1 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
    printf '%s 00:00:00+00:00' "$1"
  else
    printf '%s' "$1"
  fi
}

if [[ -n ${STATEMENT_LEDGER} ]]; then
  tsv_rows "${STATEMENT_LEDGER}" provider balance_id window_start window_end currency relpath >"${TMPDIR_RUN}/ledger.tsv"
  while IFS= read -r line || [[ -n ${line} ]]; do
    split_tsv "${line}"
    provider=${COLS[0]}
    balance=${COLS[1]:-}
    ws=${COLS[2]:-}
    we=${COLS[3]:-}
    currency=${COLS[4]:-}
    relpath=${COLS[5]:-}
    [[ -n ${provider} ]] || continue
    relpath=${relpath#./}
    sha=""
    docid=""
    if [[ -f ${ROOT}/${relpath} ]]; then
      sha=$(sha256sum "${ROOT}/${relpath}" | cut -d' ' -f1)
      docid=${STATE_ID[${sha}]:-}
    fi
    if [[ -z ${docid} ]]; then
      # The archive pass records every statement it has seen; a missing entry
      # means the file was never archived (or is absent from --root), and a
      # ledger row without a document would claim a statement Paperless lacks.
      warn "statement has no state entry (not archived, or missing under --root): ${relpath}"
      FAILED_ITEMS+=("${relpath}: statement has no archived document")
      bump ledger-missing
      continue
    fi
    value="${provider}/${balance}/${ws:0:7}"
    if ((DRY_RUN)); then
      bump ledger
      printf 'LEDGER %s doc=%s %s %s\n' "${sha:0:12}" "${docid}" "${value}" "${relpath}"
      continue
    fi
    ensure_named tags bank-sync '{"matching_algorithm":0,"is_inbox_tag":false}'
    TAG_BS=${NAME_ID}
    ensure_named custom_fields bank_sync_statement '{"data_type":"string"}'
    planned=$(cf_json "${NAME_ID}" "${value}")
    patch_document "${docid}" "${TAG_BS}" "${planned}"
    case ${PATCH_RC} in
    0 | 2) ;;
    *)
      FAILED_ITEMS+=("${relpath}: tagging statement document ${docid} failed")
      bump failed
      continue
      ;;
    esac
    dup=1
    if [[ -n ${UPLOADED_THIS_RUN[${sha}]+x} ]]; then
      dup=0
    fi
    ws_ts=$(ledger_time "${ws}")
    we_ts=$(ledger_time "${we}")
    ledger_statement "${provider}" "${balance}" "${ws_ts}" "${we_ts}" \
      "${currency}" "${sha}" "${docid}" "${dup}" "${relpath##*/}"
    if ((LEDGER_RC != 0)); then
      warn "ledger insert failed for ${relpath}"
      FAILED_ITEMS+=("${relpath}: ledger insert failed")
      bump failed
      continue
    fi
    bump ledger
    log "ledger row for ${value} -> document ${docid} (duplicate=${dup})"
    printf 'LEDGER %s doc=%s %s %s\n' "${sha:0:12}" "${docid}" "${value}" "${relpath}"
  done <"${TMPDIR_RUN}/ledger.tsv"
fi

# ── summary ────────────────────────────────────────────────────────────────

# Assembled as plain string assignments: a command substitution inside a
# printf argument list would hide the exit status of the command within it.
SUMMARY_LINE="# files=${#FILES[@]} planned=${COUNT[planned]:-0} document=${COUNT[document]:-0}"
SUMMARY_LINE+=" upload=${COUNT[upload]:-0} exists=${COUNT[exists]:-0} duplicate=${COUNT[duplicate]:-0}"
SUMMARY_LINE+=" tagged=${COUNT[tagged]:-0} converged=${COUNT[converged]:-0} skip-limit=${COUNT[skip_limit]:-0}"
SUMMARY_LINE+=" failed=${#FAILED_ITEMS[@]}"
printf '%s\n' "${SUMMARY_LINE}"
SUMMARY_LINE="# skip: junk=${COUNT[skip_junk]:-0} secret=${COUNT[skip_secret]:-0} media=${COUNT[skip_media]:-0}"
SUMMARY_LINE+=" web-source=${COUNT[skip_web_source]:-0} asset=${COUNT[skip_asset]:-0} container=${COUNT[skip_container]:-0}"
SUMMARY_LINE+=" bank-data=${COUNT[skip_bank_data]:-0} other=${COUNT[skip_other]:-0}"
if ((${#OTHER_EXT[@]})); then
  SUMMARY_LINE+=" ("
  sep=""
  for e in "${!OTHER_EXT[@]}"; do
    SUMMARY_LINE+="${sep}${e:-(none)}=${OTHER_EXT[${e}]}"
    sep=","
  done
  SUMMARY_LINE+=")"
fi
SUMMARY_LINE+=" unreadable=${COUNT[skip_unreadable]:-0} skipped=${COUNT[skip_skipped]:-0}"
printf '%s\n' "${SUMMARY_LINE}"
SUMMARY_LINE="# links: linked=${COUNT[linked]:-0}"
for how in reference reference+amount anchored-id amount+date amount+date+name; do
  key="how-${how}"
  SUMMARY_LINE+=" ${how}=${COUNT[${key//-/_}]:-0}"
done
SUMMARY_LINE+=" already-linked=${COUNT[already_linked]:-0} unmatched=${COUNT[unmatched]:-0}"
for why in no-amount no-date no-candidate ambiguous; do
  key="why-${why}"
  SUMMARY_LINE+=" ${why}=${COUNT[${key//-/_}]:-0}"
done
printf '%s\n' "${SUMMARY_LINE}"
printf '# ledger: rows=%s missing=%s\n' "${COUNT[ledger]:-0}" "${COUNT[ledger_missing]:-0}"
if [[ -n ${UNMATCHED_DEFAULT_OUT} ]]; then
  printf '# unmatched-out: %s\n' "${UNMATCHED_DEFAULT_OUT}"
fi
if ((${#FAILED_ITEMS[@]})); then
  printf '# failed items:\n'
  for item in "${FAILED_ITEMS[@]}"; do
    printf '#   %s\n' "${item}"
  done
fi
if ((DRY_RUN)); then
  log "dry-run complete (no Paperless, state or database writes)"
fi

if ((${#FAILED_ITEMS[@]})); then
  exit 2
fi
exit 0
