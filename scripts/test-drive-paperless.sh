#!/usr/bin/env bash
# Fixture test for the drive-paperless ingest pipeline + the google-sync
# config-check go-live gate.
#
# Usage: test-drive-paperless.sh <ingest-main> <ingest-batch1> <ingest-cap1> <ingest-images1> <google-sync-config-check>
#
# The three ingest variants are the REAL rendered wrappers (writeShellApplication,
# lint already ran at build time) with (a) the curl wrapper-PATH entry
# sed-prepended with a stub bin dir (controlled API responses, arg logging,
# failure injection) and (b) the baked /mnt/pool source paths sed-rewritten
# onto scratch trees (discordsync-attachments-migrate fixture pattern).
# jq/coreutils/find/grep stay REAL from the wrapper PATH.
#
# Legs:
#   1  happy path: 3 docs uploaded (pdf/docx/txt), extensions+images+zip
#      skipped, metadata fields asserted, journal written, second run = 0
#      uploads (idempotent), last_success touched, missing second source
#      (gwork) skipped without failing the run
#   2  batch cap 1: exactly one upload per run, sorted order, drain over runs
#   3  size cap 1MB: oversized file skipped
#   4  upload failure injection: unit exits non-zero, no journal advance,
#      no last_success, failed.log populated
#   5  changed file size re-uploads (Drive revision semantics)
#   6  google-sync config-check: placeholder INI fails with checklist
#      pointer, valid 3-remote INI passes, missing remote fails
#   7  images→Immich routing (ingestImages variant incl. the hyphenated
#      gdrive-shared tag — the slug bash-identifier pin): preflight
#      (ping + /api/users/me key check), photo routed to /api/assets with
#      x-api-key + ISO fileCreatedAt/fileModifiedAt + filename, doc still
#      goes to paperless, journal idempotence, immich failure injection
#      fails the run
#   7d Immich ping dead: the preflight fails the WHOLE run (exit 1, the
#      one-pipeline message, no other API call, no last_success)
#   7e journal miss + Immich status=duplicate (HTTP 200): the re-sent file
#      is journaled and counted, the run stays green
#   8  PLACEHOLDER immich key rejected with the runbook pointer
#   9  the journal as a sorted set: a tab in a name is journaled and
#      skipped on the second run; compaction drops a line only when its
#      file is missing at two passes (a file back after one pass stays
#      journaled and is not uploaded again)
#  10  a walk that reports errors (an unreadable directory) fails the
#      run and compacts nothing; skipped under root
set -euo pipefail

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

MAIN_SCRIPT="${1:?usage: test-drive-paperless.sh <main> <batch1> <cap1> <images1> <gs-config-check>}"
BATCH1_SCRIPT="${2:?}"
CAP1_SCRIPT="${3:?}"
IMAGES1_SCRIPT="${4:?}"
GS_CONFIG_CHECK="${5:?}"

scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
stub="$scratch/stub"
mirror="$scratch/mirror"
mirror_img="$scratch/mirror-img"
state="$scratch/state"
log="$scratch/curl-invocations.log"
counter="$scratch/id-counter"
mkdir -p "$stub/bin" "$mirror/sub" "$mirror_img" "$state"

# --- stub curl: logs one INV line per call, serves canned responses -------
# Shebang is rewritten to the sandbox bash (/usr/bin/env does not exist in
# the nix build sandbox — proven live 2026-10-19).
cat >"$stub/bin/curl" <<'STUB'
#!/STUB_SHEBANG_PLACEHOLDER
log="${CURL_LOG:?stub curl needs CURL_LOG}"
{
  printf 'INV BEGIN\n'
  for a in "$@"; do printf 'ARG [%s]\n' "$a"; done
  printf 'INV END\n'
} >>"$log"
if [[ "$*" == *"post_document"* ]]; then
  if [ -n "${CURL_FAIL_DOCUMENT:-}" ]; then
    echo "stub curl: injected failure" >&2
    exit 22
  fi
  printf 'ok\n'
  exit 0
fi
if [[ "$*" == *"/api/assets"* ]] && [[ "$*" == *"-X POST"* ]]; then
  if [ -n "${CURL_FAIL_ASSETS:-}" ]; then
    echo "stub curl: injected immich failure" >&2
    exit 22
  fi
  n="$(cat "${CURL_COUNTER:?stub curl needs CURL_COUNTER}" 2>/dev/null || echo 100)"
  n=$((n + 1))
  echo "$n" >"$CURL_COUNTER"
  # A byte-identical re-upload is answered by the real Immich with HTTP 200
  # and status=duplicate; the leg asks for that answer with CURL_ASSETS_DUPLICATE.
  if [ -n "${CURL_ASSETS_DUPLICATE:-}" ]; then
    printf '{"id": "asset-%d", "status": "duplicate"}\n' "$n"
  else
    printf '{"id": "asset-%d", "status": "created"}\n' "$n"
  fi
  exit 0
fi
if [[ "$*" == *"/api/users/me"* ]]; then
  printf '200\n'
  exit 0
fi
if [[ "$*" == *"/api/server/ping"* ]]; then
  # A dead Immich: curl's own exit 7 (connection refused) and no body.
  if [ -n "${CURL_FAIL_PING:-}" ]; then
    echo "stub curl: injected ping failure" >&2
    exit 7
  fi
  printf 'pong\n'
  exit 0
fi
if [[ "$*" == *"-X POST"* ]]; then
  n="$(cat "${CURL_COUNTER:?stub curl needs CURL_COUNTER}" 2>/dev/null || echo 100)"
  n=$((n + 1))
  echo "$n" >"$CURL_COUNTER"
  printf '{"id": %d, "name": "created-%d"}\n' "$n" "$n"
  exit 0
fi
if [[ "$*" == *"/api/correspondents/"* ]] || [[ "$*" == *"/api/tags/"* ]]; then
  printf '{"count": 0, "results": []}\n'
  exit 0
fi
printf 'ok\n'
STUB
chmod +x "$stub/bin/curl"
sed -i "1s|.*|#!$(command -v bash)|" "$stub/bin/curl"

docs_uploaded() { grep -c 'ARG \[http://127.0.0.1:1/api/documents/post_document/\]' "$log" 2>/dev/null || true; }
assets_uploaded() { grep -c 'ARG \[http://127.0.0.1:1/api/assets\]' "$log" 2>/dev/null || true; }
calls_logged() { grep -c 'INV BEGIN' "$log" 2>/dev/null || true; }
reset_log() { : >"$log"; }

# prep <script> <out>: PATH-stub + source-path rewrite onto scratch
prep() {
  sed -e "s|^export PATH=\"|export PATH=\"$stub/bin:|" \
    -e "s|/mnt/pool/backups/google-drive-work|$scratch/nonexistent-gwork|g" \
    -e "s|/mnt/pool/backups/google-drive|$mirror|g" "$1" >"$2"
  chmod +x "$2"
}

run_ingest() { # <prepared-script> [extra env as VAR=val before script? no — via env command]
  env \
    DRIVE_PAPERLESS_URL="http://127.0.0.1:1" \
    DRIVE_PAPERLESS_TOKEN="testtoken" \
    DRIVE_PAPERLESS_STATE="$state" \
    CURL_LOG="$log" \
    CURL_COUNTER="$counter" \
    bash "$1"
}

# --- fixture tree ----------------------------------------------------------
printf '%%PDF-1.4 test a' >"$mirror/a.pdf"
printf 'doc b' >"$mirror/sub/b.docx"
printf 'text c' >"$mirror/c.txt"
printf 'photo bytes' >"$mirror/photo.jpg"
printf 'video bytes' >"$mirror/video.mp4"
printf 'zip bytes' >"$mirror/takeout-2026.zip"
printf 'x' >"$mirror/$(printf 'we\nird').pdf"
touch -d '2024-03-05 12:00' "$mirror/a.pdf"

prep "$MAIN_SCRIPT" "$scratch/main.sh"
prep "$BATCH1_SCRIPT" "$scratch/batch1.sh"
prep "$CAP1_SCRIPT" "$scratch/cap1.sh"
# images variant scans its OWN tree (earlier legs' files must not ride
# along); sed rewrites google-drive-work → nonexistent-gwork FIRST, then
# google-drive-shared → nonexistent-shared, then the bare google-drive
# prefix → $mirror_img (order matters — shared is a prefix collision).
prep_images() {
  sed -e "s|^export PATH=\"|export PATH=\"$stub/bin:|" \
    -e "s|/mnt/pool/backups/google-drive-work|$scratch/nonexistent-gwork|g" \
    -e "s|/mnt/pool/backups/google-drive-shared|$scratch/nonexistent-shared|g" \
    -e "s|/mnt/pool/backups/google-drive|$mirror_img|g" "$1" >"$2"
  chmod +x "$2"
}
prep_images "$IMAGES1_SCRIPT" "$scratch/images1.sh"

# big file for the size-cap variant (2MB > 1MB cap)
head -c 2097152 /dev/zero >"$mirror/toolarge.pdf" 2>/dev/null || dd if=/dev/zero of="$mirror/toolarge.pdf" bs=1024 count=2048 status=none

echo "== leg 1: happy path =="
out="$(run_ingest "$scratch/main.sh")" || fail "leg1: run exited non-zero: $out"
echo "$out" | grep -q 'uploaded=4' || fail "leg1: expected uploaded=4 (incl. 2MB toolarge.pdf under the 100MB cap), got: $out"
echo "$out" | grep -q 'failed=0' || fail "leg1: expected failed=0"
echo "$out" | grep -q 'missing_source=1' || fail "leg1: expected missing_source=1 (absent gwork source)"
[ -f "$state/last_success" ] || fail "leg1: last_success not touched"
[ "$(wc -l <"$state/journal.tsv")" -eq 4 ] || fail "leg1: journal must have 4 lines, has $(wc -l <"$state/journal.tsv")"
grep -q $'gdrive\ta.pdf\t' "$state/journal.tsv" || fail "leg1: a.pdf not journaled"
# uploads in sorted order, correct fields
grep -q 'ARG \[document=@'"$mirror"'/a.pdf\]' "$log" || fail "leg1: a.pdf not uploaded"
grep -q 'ARG \[document=@'"$mirror"'/c.txt\]' "$log" || fail "leg1: c.txt not uploaded"
grep -q 'ARG \[document=@'"$mirror"'/sub/b.docx\]' "$log" || fail "leg1: sub/b.docx not uploaded"
grep -q 'ARG \[title=b\]' "$log" || fail "leg1: title=b (stem) missing"
grep -Eq 'ARG \[created=[0-9]{4}-[0-9]{2}-[0-9]{2}\]' "$log" || fail "leg1: created date field missing"
grep -Eq 'ARG \[correspondent=[0-9]+\]' "$log" || fail "leg1: correspondent field missing"
# two tags per upload (global + source)
tag_args=$(grep -Ec 'ARG \[tags=[0-9]+\]' "$log" || true)
[ "$tag_args" -ge 8 ] || fail "leg1: expected >=8 tags args (4 docs x 2), got $tag_args"
# skips: image, video, zip, newline-name
grep -q 'photo.jpg' "$log" && fail "leg1: photo.jpg must be skipped (images off)"
grep -q 'video.mp4' "$log" && fail "leg1: video.mp4 must be skipped"
grep -q 'takeout' "$log" && fail "leg1: takeout zip must be skipped"
grep -q 'ird.pdf' "$log" && fail "leg1: newline-in-name file must be skipped"
# metadata ensured via API before uploads
grep -q '/api/correspondents/' "$log" || fail "leg1: correspondent ensure call missing"
grep -q '/api/tags/' "$log" || fail "leg1: tag ensure call missing"
first_doc=$(grep -n 'post_document' "$log" | head -1 | cut -d: -f1)
first_tag=$(grep -n '/api/tags/' "$log" | head -1 | cut -d: -f1)
[ "$first_tag" -lt "$first_doc" ] || fail "leg1: metadata must be ensured before uploads"

echo "== leg 1b: idempotent second run =="
reset_log
out="$(run_ingest "$scratch/main.sh")" || fail "leg1b: second run exited non-zero"
echo "$out" | grep -q 'uploaded=0' || fail "leg1b: expected uploaded=0, got: $out"
[ "$(docs_uploaded)" -eq 0 ] || fail "leg1b: no upload calls expected"

echo "== leg 2: batch cap =="
state2="$scratch/state-batch1"
mkdir -p "$state2"
for i in 1 2 3 4; do
  reset_log
  env DRIVE_PAPERLESS_URL="http://127.0.0.1:1" DRIVE_PAPERLESS_TOKEN=t \
    DRIVE_PAPERLESS_STATE="$state2" CURL_LOG="$log" CURL_COUNTER="$counter" \
    bash "$scratch/batch1.sh" >"$scratch/batch1-$i.out" 2>&1 ||
    fail "leg2: run $i exited non-zero: $(cat "$scratch/batch1-$i.out")"
  [ "$(docs_uploaded)" -eq 1 ] || fail "leg2: run $i must upload exactly 1, got $(docs_uploaded)"
done
reset_log
env DRIVE_PAPERLESS_URL="http://127.0.0.1:1" DRIVE_PAPERLESS_TOKEN=t \
  DRIVE_PAPERLESS_STATE="$state2" CURL_LOG="$log" CURL_COUNTER="$counter" \
  bash "$scratch/batch1.sh" >"$scratch/batch1-5.out" 2>&1 ||
  fail "leg2: run 5 exited non-zero"
[ "$(docs_uploaded)" -eq 0 ] || fail "leg2: run 5 must upload 0 (queue drained)"
[ "$(wc -l <"$state2/journal.tsv")" -eq 4 ] || fail "leg2: journal must hold 4 after drain"

echo "== leg 3: size cap =="
state3="$scratch/state-cap1"
mkdir -p "$state3"
reset_log
env DRIVE_PAPERLESS_URL="http://127.0.0.1:1" DRIVE_PAPERLESS_TOKEN=t \
  DRIVE_PAPERLESS_STATE="$state3" CURL_LOG="$log" CURL_COUNTER="$counter" \
  bash "$scratch/cap1.sh" >"$scratch/cap1.out" 2>&1 ||
  fail "leg3: run exited non-zero: $(cat "$scratch/cap1.out")"
grep -q 'toolarge' "$log" && fail "leg3: oversized file must be skipped"

echo "== leg 4: upload failure =="
state4="$scratch/state-fail"
mkdir -p "$state4"
reset_log
env DRIVE_PAPERLESS_URL="http://127.0.0.1:1" DRIVE_PAPERLESS_TOKEN=t \
  DRIVE_PAPERLESS_STATE="$state4" CURL_LOG="$log" CURL_COUNTER="$counter" \
  CURL_FAIL_DOCUMENT=1 bash "$scratch/main.sh" >"$scratch/fail.out" 2>&1 &&
  fail "leg4: run must exit non-zero when uploads fail"
[ -f "$state4/last_success" ] && fail "leg4: last_success must NOT be touched on failures"
[ -s "$state4/failed.log" ] || fail "leg4: failed.log must record failures"
[ "$(wc -l <"$state4/journal.tsv" 2>/dev/null || echo 0)" -eq 0 ] || fail "leg4: journal must stay empty on failures"
echo "== leg 5: changed size re-uploads =="
printf '%%PDF-1.4 test a REVISED longer content' >"$mirror/a.pdf"
reset_log
out="$(run_ingest "$scratch/main.sh")" || fail "leg5: run exited non-zero"
echo "$out" | grep -q 'uploaded=1' || fail "leg5: expected uploaded=1 for revised a.pdf, got: $out"

echo "== leg 6: google-sync config-check =="
gsbad="$scratch/rclone-placeholder.conf"
cat >"$gsbad" <<'EOF'
[gdrive]
type = drive
token = REPLACE_WITH_TOKEN_JSON
EOF
if RCLONE_CONFIG_PATH="$gsbad" "$GS_CONFIG_CHECK" >"$scratch/gs1.out" 2>&1; then
  fail "leg6: placeholder config must fail the check"
fi
grep -q 'OAuth placeholders' "$scratch/gs1.out" || fail "leg6: failure must point at the go-live checklist"

gsok="$scratch/rclone-ok.conf"
cat >"$gsok" <<'EOF'
[gdrive]
type = drive
token = {"access_token":"x"}
[gdrive-shared]
type = drive
shared_with_me = true
token = {"access_token":"x"}
[gwork]
type = drive
team_drive = 0AAFake
token = {"access_token":"x"}
EOF
RCLONE_CONFIG_PATH="$gsok" "$GS_CONFIG_CHECK" >"$scratch/gs2.out" 2>&1 ||
  fail "leg6: valid 3-remote config must pass: $(cat "$scratch/gs2.out")"

gsmiss="$scratch/rclone-missing.conf"
cat >"$gsmiss" <<'EOF'
[gdrive]
type = drive
token = {"access_token":"x"}
[gdrive-shared]
type = drive
token = {"access_token":"x"}
EOF
if RCLONE_CONFIG_PATH="$gsmiss" "$GS_CONFIG_CHECK" >"$scratch/gs3.out" 2>&1; then
  fail "leg6: config missing a configured remote must fail"
fi
grep -q "remote 'gwork:' missing" "$scratch/gs3.out" || fail "leg6: failure must name the missing remote"

echo "== leg 7: images route to immich =="
state7="$scratch/state-images1"
mkdir -p "$state7"
reset_log
printf 'photo bytes v1' >"$mirror_img/photo.jpg"
printf 'heic bytes' >"$mirror_img/snap.heic"
printf '%%PDF-1.4 business doc' >"$mirror_img/report.pdf"
run7() {
  env \
    DRIVE_PAPERLESS_URL="http://127.0.0.1:1" \
    DRIVE_PAPERLESS_TOKEN="testtoken" \
    DRIVE_PAPERLESS_STATE="$state7" \
    IMMICH_URL="http://127.0.0.1:1" \
    IMMICH_API_KEY="testkey" \
    CURL_LOG="$log" \
    CURL_COUNTER="$counter" \
    bash "$1"
}
out="$(run7 "$scratch/images1.sh")" || fail "leg7: run exited non-zero: $out"
echo "$out" | grep -q 'uploaded=3 (docs=1 images=2)' || fail "leg7: expected uploaded=3 (docs=1 images=2), got: $out"
echo "$out" | grep -q 'missing_source=2' || fail "leg7: expected missing_source=2 (gwork + gdrive-shared dirs absent), got: $out"
# preflight ran before any upload
first_asset=$(grep -n 'ARG \[http://127.0.0.1:1/api/assets\]' "$log" | head -1 | cut -d: -f1)
first_me=$(grep -n 'ARG \[http://127.0.0.1:1/api/users/me\]' "$log" | head -1 | cut -d: -f1)
[ -n "$first_me" ] && [ -n "$first_asset" ] && [ "$first_me" -lt "$first_asset" ] || fail "leg7: key preflight must precede uploads"
grep -q 'ARG \[x-api-key: testkey\]' "$log" || fail "leg7: immich calls must carry the x-api-key header"
grep -q 'ARG \[assetData=@'"$mirror_img"'/photo.jpg\]' "$log" || fail "leg7: photo.jpg not uploaded to immich"
grep -q 'ARG \[filename=photo.jpg\]' "$log" || fail "leg7: filename field missing"
grep -Eq 'ARG \[fileCreatedAt=[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z\]' "$log" || fail "leg7: fileCreatedAt ISO field missing"
grep -Eq 'ARG \[fileModifiedAt=[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z\]' "$log" || fail "leg7: fileModifiedAt ISO field missing"
grep -q 'ARG \[assetData=@'"$mirror_img"'/snap.heic\]' "$log" || fail "leg7: heic must route to immich"
# the doc still goes to paperless, NOT immich; the images never hit paperless
[ "$(assets_uploaded)" -eq 2 ] || fail "leg7: exactly 2 immich uploads expected, got $(assets_uploaded)"
grep -q 'ARG \[document=@'"$mirror_img"'/report.pdf\]' "$log" || fail "leg7: report.pdf must still go to paperless"
grep -q 'ARG \[document=@'"$mirror_img"'/photo.jpg\]' "$log" && fail "leg7: photo.jpg must NOT go to paperless"
[ -f "$state7/last_success" ] || fail "leg7: last_success not touched"
[ "$(wc -l <"$state7/journal.tsv")" -eq 3 ] || fail "leg7: journal must hold 3 lines"
# idempotent second run
reset_log
out="$(run7 "$scratch/images1.sh")" || fail "leg7b: second run exited non-zero"
echo "$out" | grep -q 'uploaded=0 ' || fail "leg7b: expected uploaded=0, got: $out"
# immich failure injection: run fails, no last_success, journal stays at 3
state7f="$scratch/state-images-fail"
mkdir -p "$state7f"
printf 'another photo' >"$mirror_img/extra.png"
reset_log
env DRIVE_PAPERLESS_URL="http://127.0.0.1:1" DRIVE_PAPERLESS_TOKEN=t \
  DRIVE_PAPERLESS_STATE="$state7f" IMMICH_URL="http://127.0.0.1:1" IMMICH_API_KEY=t \
  CURL_LOG="$log" CURL_COUNTER="$counter" CURL_FAIL_ASSETS=1 \
  bash "$scratch/images1.sh" >"$scratch/images-fail.out" 2>&1 &&
  fail "leg7c: run must exit non-zero when immich uploads fail"
[ -f "$state7f/last_success" ] && fail "leg7c: last_success must NOT be touched on immich failures"
[ -s "$state7f/failed.log" ] || fail "leg7c: failed.log must record immich failures"

echo "== leg 7d: immich ping dead (the preflight fails the whole run) =="
state7p="$scratch/state-images-ping"
mkdir -p "$state7p"
reset_log
rc=0
out="$(env DRIVE_PAPERLESS_URL="http://127.0.0.1:1" DRIVE_PAPERLESS_TOKEN=t \
  DRIVE_PAPERLESS_STATE="$state7p" IMMICH_URL="http://127.0.0.1:1" IMMICH_API_KEY=t \
  CURL_LOG="$log" CURL_COUNTER="$counter" CURL_FAIL_PING=1 \
  bash "$scratch/images1.sh" 2>&1)" || rc=$?
[ "$rc" -eq 1 ] || fail "leg7d: a dead Immich ping must exit 1, got $rc: $out"
echo "$out" | grep -q 'docs + images are one pipeline' || fail "leg7d: the one-pipeline message is missing: $out"
grep -q 'ARG \[http://127.0.0.1:1/api/server/ping\]' "$log" || fail "leg7d: the ping must be probed"
[ "$(calls_logged)" -eq 1 ] || fail "leg7d: a dead ping must end the run before any other API call, $(calls_logged) calls logged"
[ -f "$state7p/last_success" ] && fail "leg7d: last_success must NOT be touched"
[ -s "$state7p/failed.log" ] && fail "leg7d: nothing was uploaded, so failed.log must stay empty"

echo "== leg 7e: journal miss answered with status=duplicate (HTTP 200) =="
state7d="$scratch/state-images-dup"
mkdir -p "$state7d"
reset_log
out="$(env DRIVE_PAPERLESS_URL="http://127.0.0.1:1" DRIVE_PAPERLESS_TOKEN=t \
  DRIVE_PAPERLESS_STATE="$state7d" IMMICH_URL="http://127.0.0.1:1" IMMICH_API_KEY=t \
  CURL_LOG="$log" CURL_COUNTER="$counter" \
  bash "$scratch/images1.sh" 2>&1)" || fail "leg7e: first run exited non-zero: $out"
echo "$out" | grep -q 'uploaded=4 ' || fail "leg7e: first run must upload 4 (1 doc + 3 images), got: $out"
[ "$(wc -l <"$state7d/journal.tsv")" -eq 4 ] || fail "leg7e: journal must hold 4 after the first run"
# the journal loses the photo's line (a lost or truncated journal)
grep -v $'^gdrive\tphoto\.jpg\t' "$state7d/journal.tsv" >"$state7d/journal.tsv.miss"
[ "$(wc -l <"$state7d/journal.tsv.miss")" -eq 3 ] || fail "leg7e: the journal miss must drop exactly the photo's line"
cat "$state7d/journal.tsv.miss" >"$state7d/journal.tsv"
touch -d '2020-01-01' "$scratch/epoch" "$state7d/last_success"
reset_log
out="$(env DRIVE_PAPERLESS_URL="http://127.0.0.1:1" DRIVE_PAPERLESS_TOKEN=t \
  DRIVE_PAPERLESS_STATE="$state7d" IMMICH_URL="http://127.0.0.1:1" IMMICH_API_KEY=t \
  CURL_LOG="$log" CURL_COUNTER="$counter" CURL_ASSETS_DUPLICATE=1 \
  bash "$scratch/images1.sh" 2>&1)" || fail "leg7e: a duplicate answer (HTTP 200) must not fail the run: $out"
echo "$out" | grep -q 'uploaded=1 (docs=0 images=1) failed=0 ' || fail "leg7e: the journal-missed photo must be re-sent and counted once, got: $out"
[ "$(assets_uploaded)" -eq 1 ] || fail "leg7e: exactly the missed photo is re-sent, got $(assets_uploaded)"
grep -q 'ARG \[assetData=@'"$mirror_img"'/photo.jpg\]' "$log" || fail "leg7e: photo.jpg must be re-sent after the journal miss"
[ "$(docs_uploaded)" -eq 0 ] || fail "leg7e: no doc is re-sent"
[ "$(wc -l <"$state7d/journal.tsv")" -eq 4 ] || fail "leg7e: the journal must hold the re-sent photo again (4 lines), has $(wc -l <"$state7d/journal.tsv")"
grep -q $'^gdrive\tphoto\.jpg\t' "$state7d/journal.tsv" || fail "leg7e: the re-sent photo is not journaled"
[ "$state7d/last_success" -nt "$scratch/epoch" ] || fail "leg7e: last_success must be touched by the green run"
[ -s "$state7d/failed.log" ] && fail "leg7e: a duplicate answer must not land in failed.log"

echo "== leg 8: missing immich key (unconverged env file) rejected =="
state8="$scratch/state-images-ph"
mkdir -p "$state8"
reset_log
out="$(env -u IMMICH_API_KEY DRIVE_PAPERLESS_URL="http://127.0.0.1:1" DRIVE_PAPERLESS_TOKEN=t \
  DRIVE_PAPERLESS_STATE="$state8" IMMICH_URL="http://127.0.0.1:1" \
  CURL_LOG="$log" CURL_COUNTER="$counter" \
  bash "$scratch/images1.sh" 2>&1)" && fail "leg8: missing key must fail the run"
echo "$out" | grep -q 'immich-api-key-provision' || fail "leg8: failure must point at the converger (immich-api-key-provision)"
[ "$(assets_uploaded)" -eq 0 ] || fail "leg8: no immich uploads may happen without a key"

echo "== leg 9: sorted journal lookup, a tab in a name, two-pass compaction =="
state9="$scratch/state-compact"
mkdir -p "$state9"
reset_log
tabname="$mirror/$(printf 'with\ttab.pdf')"
printf 'tab doc' >"$tabname"
printf 'd doc' >"$mirror/d.txt"
printf 'e doc' >"$mirror/e.txt"
run9() {
  env DRIVE_PAPERLESS_URL="http://127.0.0.1:1" DRIVE_PAPERLESS_TOKEN=t \
    DRIVE_PAPERLESS_STATE="$state9" CURL_LOG="$log" CURL_COUNTER="$counter" \
    bash "$scratch/main.sh" 2>&1
}
out="$(run9)" || fail "leg9: first run exited non-zero: $out"
# a.pdf, sub/b.docx, c.txt, toolarge.pdf, the tab-named file, d.txt, e.txt
echo "$out" | grep -q 'uploaded=7 (docs=7 images=0)' || fail "leg9: first run must upload 7, got: $out"
[ "$(wc -l <"$state9/journal.tsv")" -eq 7 ] || fail "leg9: journal must hold 7 lines"
grep -q "ARG \[document=@$mirror/with"$'\t'"tab.pdf\]" "$log" || fail "leg9: the tab-named file must be uploaded"
echo "$out" | grep -q 'compaction pass: 0 journal line(s) dropped' || fail "leg9: the first pass of an empty journal drops nothing: $out"
reset_log
out="$(run9)" || fail "leg9: second run exited non-zero: $out"
echo "$out" | grep -q 'uploaded=0 ' || fail "leg9: expected uploaded=0 through the sorted lookup, got: $out"
# c.txt is gone for good, e.txt for one pass only; the pass is due
rm -f "$mirror/c.txt"
mv "$mirror/e.txt" "$scratch/e.txt.hidden"
touch -d '2020-01-01' "$state9/compacted_at"
reset_log
out="$(run9)" || fail "leg9: compaction pass 1 exited non-zero: $out"
echo "$out" | grep -q 'uploaded=0 ' || fail "leg9: pass 1 must upload nothing, got: $out"
[ "$(wc -l <"$state9/journal.tsv")" -eq 7 ] || fail "leg9: a file missing at one pass only must stay journaled (journal has $(wc -l <"$state9/journal.tsv"))"
echo "$out" | grep -q 'compaction pass: 0 journal line(s) dropped (files gone at two passes), 2 missing a first time' || fail "leg9: pass 1 must remember two missing lines, got: $out"
[ "$(wc -l <"$state9/journal.absent")" -eq 2 ] || fail "leg9: journal.absent must hold the two lines missing a first time"
mv "$scratch/e.txt.hidden" "$mirror/e.txt"
touch -d '2020-01-01' "$state9/compacted_at"
reset_log
out="$(run9)" || fail "leg9: compaction pass 2 exited non-zero: $out"
echo "$out" | grep -q 'uploaded=0 ' || fail "leg9: a file missing at one pass and back must not be uploaded again, got: $out"
echo "$out" | grep -q 'compaction pass: 1 journal line(s) dropped' || fail "leg9: pass 2 must drop the line missing at two passes, got: $out"
grep -q $'^gdrive\tc.txt\t' "$state9/journal.tsv" && fail "leg9: the line of the file gone at two passes must leave the journal"
grep -q $'^gdrive\te.txt\t' "$state9/journal.tsv" || fail "leg9: the line of the file that came back must stay"
[ "$(wc -l <"$state9/journal.tsv")" -eq 6 ] || fail "leg9: journal must hold 6 lines after pass 2, has $(wc -l <"$state9/journal.tsv")"
# pass 3: nothing is missing any more, the memory empties
touch -d '2020-01-01' "$state9/compacted_at"
reset_log
out="$(run9)" || fail "leg9: compaction pass 3 exited non-zero: $out"
echo "$out" | grep -q 'compaction pass: 0 journal line(s) dropped (files gone at two passes), 0 missing a first time' || fail "leg9: pass 3 must find nothing missing, got: $out"
[ -s "$state9/journal.absent" ] && fail "leg9: journal.absent must be empty once nothing is missing"
[ "$(wc -l <"$state9/journal.tsv")" -eq 6 ] || fail "leg9: the journal must stay at 6 lines"

echo "== leg 10: a walk that reports errors fails the run and compacts nothing =="
if [ "$(id -u)" -eq 0 ]; then
  echo "leg 10: skipped under root (an unreadable directory is readable for root)"
else
  mkdir "$mirror/locked"
  printf 'locked doc' >"$mirror/locked/x.pdf"
  reset_log
  out="$(run9)" || fail "leg10: run with the readable new directory exited non-zero: $out"
  echo "$out" | grep -q 'uploaded=1 ' || fail "leg10: the file in the new directory must upload, got: $out"
  [ "$(wc -l <"$state9/journal.tsv")" -eq 7 ] || fail "leg10: journal must hold 7 lines"
  chmod 000 "$mirror/locked"
  touch -d '2020-01-01' "$state9/compacted_at" "$state9/last_success"
  reset_log
  rc=0
  out="$(run9)" || rc=$?
  [ "$rc" -eq 1 ] || fail "leg10: a walk that reports errors must fail the run with exit 1, got $rc: $out"
  echo "$out" | grep -q "the walk of $mirror reported errors" || fail "leg10: the failed walk must be named: $out"
  echo "$out" | grep -q 'walk_errors=1' || fail "leg10: the summary must count the failed walk: $out"
  [ "$state9/last_success" -nt "$scratch/epoch" ] && fail "leg10: last_success must NOT be touched by a failed walk"
  grep -q $'^gdrive\tlocked/x.pdf\t' "$state9/journal.tsv" || fail "leg10: a failed walk must not compact the journal (x.pdf's line is gone)"
  chmod 755 "$mirror/locked"
  reset_log
  out="$(run9)" || fail "leg10: run after the directory is readable again exited non-zero: $out"
  echo "$out" | grep -q 'uploaded=0 ' || fail "leg10: nothing is re-uploaded once the walk is whole again, got: $out"
  [ "$state9/last_success" -nt "$scratch/epoch" ] || fail "leg10: last_success must be touched by the green run"
fi

echo "PASS: drive-paperless fixture all legs green"
