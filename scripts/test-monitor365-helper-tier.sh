#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
export TZ=UTC

unset HELPER_SOURCE HELPER_ARCHIVE MIN_AGE_MINUTES

FAILURES=0
LEG_ERR=""
LOCK_PID=""
ROOT=""

pass() {
  printf 'PASS: %s\n' "$1"
}

fail() {
  printf 'FAIL: %s\n' "$1"
  FAILURES=$((FAILURES + 1))
}

begin_leg() {
  LEG_ERR=""
}

leg_err() {
  if [[ -n "${LEG_ERR}" ]]; then
    LEG_ERR="${LEG_ERR}; $1"
  else
    LEG_ERR="$1"
  fi
}

end_leg() {
  local name="$1"
  if [[ -z "${LEG_ERR}" ]]; then
    pass "${name}"
  else
    fail "${name}: ${LEG_ERR}"
  fi
}

SCRIPT="$(dirname "$0")/monitor365-helper-tier.sh"
CACHE_BASE="${TIER_TEST_ROOT:-${HOME}/.cache/monitor365-screens}"
if ! mkdir -p -- "${CACHE_BASE}"; then
  printf 'FAIL: cannot create scratch root: %s\n' "${CACHE_BASE}" >&2
  exit 2
fi
export TMPDIR="${CACHE_BASE}"
ROOT="$(mktemp -d "${CACHE_BASE}/t-XXXXXX")"

stop_lock_holder() {
  local child_pid="$1"
  if [[ -n "${child_pid}" ]]; then
    kill "${child_pid}" 2>/dev/null || true
  fi
  if [[ -n "${LOCK_PID}" ]]; then
    kill "${LOCK_PID}" 2>/dev/null || true
    wait "${LOCK_PID}" 2>/dev/null || true
    LOCK_PID=""
  fi
}

cleanup() {
  if [[ -n "${LOCK_PID}" ]]; then
    stop_lock_holder ""
  fi
  if [[ -n "${ROOT}" && -d "${ROOT}" && "${ROOT}" == "${CACHE_BASE}/t-"* ]]; then
    find "${ROOT}" -mindepth 1 -delete && rmdir "${ROOT}"
    ROOT=""
  fi
}
trap cleanup EXIT

make_file() {
  local path="$1"
  local content="$2"
  local timestamp="$3"
  printf '%s\n' "${content}" > "${path}"
  touch -d "${timestamp}" -- "${path}"
}

count_matching_files() {
  local dir="$1"
  local pattern="$2"
  local tmp_list="${ROOT}/.count.tmp"
  find "${dir}" -mindepth 1 -maxdepth 1 -type f -name "${pattern}" -printf '.\n' > "${tmp_list}"
  local n
  n="$(wc -l < "${tmp_list}")"
  printf '%d\n' "${n//[[:space:]]/}"
}

assert_all_lines_prefixed() {
  local text="$1"
  if [[ -z "${text}" ]]; then
    leg_err "expected prefixed output, got empty output"
    return 0
  fi
  local tmp_out="${ROOT}/.prefix.tmp"
  printf '%s\n' "${text}" > "${tmp_out}"
  local rc=0
  local bad_count=""
  bad_count="$(grep -c -v '^monitor365-helper-tier: ' "${tmp_out}")" || rc=$?
  if [[ "${rc}" -ne 1 || "${bad_count}" != "0" ]]; then
    leg_err "not all output lines prefixed with monitor365-helper-tier:"
  fi
}

count_matching_lines() {
  local text="$1"
  local pattern="$2"
  local tmp_out="${ROOT}/.grep.tmp"
  printf '%s\n' "${text}" > "${tmp_out}"
  local rc=0
  local count=""
  count="$(grep -c -E -- "${pattern}" "${tmp_out}")" || rc=$?
  if [[ "${rc}" -eq 1 ]]; then
    printf '0\n'
    return 0
  fi
  if [[ "${rc}" -ne 0 ]]; then
    return "${rc}"
  fi
  printf '%d\n' "${count//[[:space:]]/}"
}

# Leg 1: dry-run-writes-nothing
begin_leg
L1_SRC="${ROOT}/leg1-src"
L1_ARCH="${ROOT}/leg1-archive"
mkdir -p -- "${L1_SRC}" "${L1_ARCH}"
make_file "${L1_SRC}/screenshot_20261220100000.jpg" "frame-one-day1" "2026-12-20 10:00:00 UTC"
make_file "${L1_SRC}/screenshot_20261220100500.jpg" "frame-two-day1-longer" "2026-12-20 10:05:00 UTC"
make_file "${L1_SRC}/screenshot_20261220110000.jpg" "young-frame" "10 minutes ago"
make_file "${L1_SRC}/notes.txt" "foreign-file" "2026-12-20 09:00:00 UTC"

L1_B1="$(stat -c %s -- "${L1_SRC}/screenshot_20261220100000.jpg")"
L1_B2="$(stat -c %s -- "${L1_SRC}/screenshot_20261220100500.jpg")"
L1_BYTES=$((L1_B1 + L1_B2))
L1_RC=0
L1_OUT="$(HELPER_SOURCE="${L1_SRC}" HELPER_ARCHIVE="${L1_ARCH}" bash "${SCRIPT}" --dry-run 2>&1)" || L1_RC=$?

if [[ "${L1_RC}" -ne 0 ]]; then
  leg_err "expected rc 0, got ${L1_RC}: ${L1_OUT}"
fi
assert_all_lines_prefixed "${L1_OUT}"
L1_EXPECTED_LINE="monitor365-helper-tier: would pack 2 files (${L1_BYTES} bytes) -> 2026-12-20.tar.zst"
if [[ "${L1_OUT}" != *"${L1_EXPECTED_LINE}"* ]]; then
  leg_err "missing expected would-pack line: ${L1_OUT}"
fi
L1_WOULD_COUNT="$(count_matching_lines "${L1_OUT}" '^monitor365-helper-tier: would pack ')"
if [[ "${L1_WOULD_COUNT}" -ne 1 ]]; then
  leg_err "expected 1 would pack line, got ${L1_WOULD_COUNT}"
fi
L1_TAR_COUNT="$(count_matching_files "${L1_ARCH}" '*.tar.zst')"
if [[ "${L1_TAR_COUNT}" -ne 0 ]]; then
  leg_err "dry-run wrote tar.zst archive"
fi
L1_TMP_COUNT="$(count_matching_files "${L1_ARCH}" '*.tmp')"
if [[ "${L1_TMP_COUNT}" -ne 0 ]]; then
  leg_err "dry-run left tmp file"
fi
if [[ -e "${L1_ARCH}/.last-run" ]]; then
  leg_err "dry-run wrote .last-run"
fi
L1_SRC_COUNT="$(count_matching_files "${L1_SRC}" '*')"
if [[ "${L1_SRC_COUNT}" -ne 4 ]]; then
  leg_err "dry-run modified source file count (got ${L1_SRC_COUNT})"
fi
end_leg "dry-run-writes-nothing"

# Leg 2: packs-one-day-and-deletes-only-archived
begin_leg
L2_SRC="${ROOT}/leg2-src"
L2_ARCH="${ROOT}/leg2-archive"
mkdir -p -- "${L2_SRC}" "${L2_ARCH}"
make_file "${L2_SRC}/screenshot_20261220100000.jpg" "frame-one-day1" "2026-12-20 10:00:00 UTC"
make_file "${L2_SRC}/screenshot_20261220100500.jpg" "frame-two-day1-longer" "2026-12-20 10:05:00 UTC"
make_file "${L2_SRC}/screenshot_20261220110000.jpg" "young-frame" "10 minutes ago"
make_file "${L2_SRC}/notes.txt" "foreign-file" "2026-12-20 09:00:00 UTC"

L2_RC=0
L2_OUT="$(HELPER_SOURCE="${L2_SRC}" HELPER_ARCHIVE="${L2_ARCH}" bash "${SCRIPT}" 2>&1)" || L2_RC=$?

if [[ "${L2_RC}" -ne 0 ]]; then
  leg_err "expected rc 0, got ${L2_RC}: ${L2_OUT}"
fi
assert_all_lines_prefixed "${L2_OUT}"
L2_ARCHIVE="${L2_ARCH}/2026-12-20.tar.zst"
if [[ ! -f "${L2_ARCHIVE}" ]]; then
  leg_err "missing archive 2026-12-20.tar.zst"
else
  if ! zstd -tq -- "${L2_ARCHIVE}"; then
    leg_err "zstd -tq failed on 2026-12-20.tar.zst"
  fi
  L2_LIST_RC=0
  L2_LISTING="$(zstd -dc -- "${L2_ARCHIVE}" | tar -tf -)" || L2_LIST_RC=$?
  if [[ "${L2_LIST_RC}" -ne 0 ]]; then
    leg_err "failed listing 2026-12-20.tar.zst"
  else
    L2_EXPECTED_LIST="$(printf '%s\n%s' 'screenshot_20261220100000.jpg' 'screenshot_20261220100500.jpg')"
    if [[ "${L2_LISTING}" != "${L2_EXPECTED_LIST}" ]]; then
      leg_err "archive listing mismatch: got '${L2_LISTING}'"
    fi
  fi
fi
if [[ -e "${L2_SRC}/screenshot_20261220100000.jpg" || -e "${L2_SRC}/screenshot_20261220100500.jpg" ]]; then
  leg_err "archived files still present in source"
fi
if [[ ! -f "${L2_SRC}/screenshot_20261220110000.jpg" ]]; then
  leg_err "young screenshot was removed"
fi
if [[ ! -f "${L2_SRC}/notes.txt" ]]; then
  leg_err "foreign file notes.txt was removed"
fi
L2_TMP_COUNT="$(count_matching_files "${L2_ARCH}" '*.tmp')"
if [[ "${L2_TMP_COUNT}" -ne 0 ]]; then
  leg_err "leftover tmp file in archive dir"
fi
L2_PAT='done groups=1 files=2 .* skipped-young=1 ignored=1$'
if [[ ! -f "${L2_ARCH}/.last-run" ]]; then
  leg_err "missing .last-run"
else
  L2_LAST_RUN="$(<"${L2_ARCH}/.last-run")"
  if ! [[ "${L2_LAST_RUN}" =~ ^${L2_PAT} ]]; then
    leg_err ".last-run mismatch: '${L2_LAST_RUN}'"
  fi
fi
if ! [[ "${L2_OUT}" =~ ${L2_PAT} ]]; then
  leg_err "stdout summary mismatch: '${L2_OUT}'"
fi
end_leg "packs-one-day-and-deletes-only-archived"

# Leg 3: two-days-two-archives
begin_leg
L3_SRC="${ROOT}/leg3-src"
L3_ARCH="${ROOT}/leg3-archive"
mkdir -p -- "${L3_SRC}" "${L3_ARCH}"
make_file "${L3_SRC}/screenshot_20261220080000.jpg" "day1-a" "2026-12-20 08:00:00 UTC"
make_file "${L3_SRC}/screenshot_20261220080500.jpg" "day1-b" "2026-12-20 08:05:00 UTC"
make_file "${L3_SRC}/screenshot_20261221090000.jpg" "day2-a" "2026-12-21 09:00:00 UTC"
make_file "${L3_SRC}/screenshot_20261221090500.jpg" "day2-b" "2026-12-21 09:05:00 UTC"

L3_RC=0
L3_OUT="$(HELPER_SOURCE="${L3_SRC}" HELPER_ARCHIVE="${L3_ARCH}" bash "${SCRIPT}" 2>&1)" || L3_RC=$?

if [[ "${L3_RC}" -ne 0 ]]; then
  leg_err "expected rc 0, got ${L3_RC}: ${L3_OUT}"
fi
assert_all_lines_prefixed "${L3_OUT}"
L3_A1="${L3_ARCH}/2026-12-20.tar.zst"
L3_A2="${L3_ARCH}/2026-12-21.tar.zst"
if [[ ! -f "${L3_A1}" || ! -f "${L3_A2}" ]]; then
  leg_err "expected both daily archives"
else
  if ! zstd -tq -- "${L3_A1}" || ! zstd -tq -- "${L3_A2}"; then
    leg_err "zstd -tq failed on daily archives"
  fi
  L3_LIST1_RC=0
  L3_LIST1="$(zstd -dc -- "${L3_A1}" | tar -tf -)" || L3_LIST1_RC=$?
  if [[ "${L3_LIST1_RC}" -ne 0 ]]; then
    leg_err "failed listing 2026-12-20.tar.zst"
  else
    L3_EXP1="$(printf '%s\n%s' 'screenshot_20261220080000.jpg' 'screenshot_20261220080500.jpg')"
    if [[ "${L3_LIST1}" != "${L3_EXP1}" ]]; then
      leg_err "2026-12-20 listing mismatch: '${L3_LIST1}'"
    fi
  fi
  L3_LIST2_RC=0
  L3_LIST2="$(zstd -dc -- "${L3_A2}" | tar -tf -)" || L3_LIST2_RC=$?
  if [[ "${L3_LIST2_RC}" -ne 0 ]]; then
    leg_err "failed listing 2026-12-21.tar.zst"
  else
    L3_EXP2="$(printf '%s\n%s' 'screenshot_20261221090000.jpg' 'screenshot_20261221090500.jpg')"
    if [[ "${L3_LIST2}" != "${L3_EXP2}" ]]; then
      leg_err "2026-12-21 listing mismatch: '${L3_LIST2}'"
    fi
  fi
fi
L3_SRC_COUNT="$(count_matching_files "${L3_SRC}" '*')"
if [[ "${L3_SRC_COUNT}" -ne 0 ]]; then
  leg_err "source not empty after archiving both days (got ${L3_SRC_COUNT})"
fi
L3_PAT='^done groups=2 files=4 .* skipped-young=0 ignored=0$'
if [[ ! -f "${L3_ARCH}/.last-run" ]]; then
  leg_err "missing .last-run"
else
  L3_LAST_RUN="$(<"${L3_ARCH}/.last-run")"
  if ! [[ "${L3_LAST_RUN}" =~ ${L3_PAT} ]]; then
    leg_err ".last-run mismatch: '${L3_LAST_RUN}'"
  fi
fi
end_leg "two-days-two-archives"

# Leg 4: straggler-becomes-part2 (reuses leg 2 dirs)
begin_leg
L4_SIZE_BEFORE="$(stat -c %s -- "${L2_ARCHIVE}")"
L4_SHA_LINE_BEFORE="$(sha256sum -- "${L2_ARCHIVE}")"
L4_SHA_BEFORE="${L4_SHA_LINE_BEFORE%% *}"

make_file "${L2_SRC}/screenshot_20261220101000.jpg" "straggler-frame-day1" "2026-12-20 10:10:00 UTC"

L4_RC=0
L4_OUT="$(HELPER_SOURCE="${L2_SRC}" HELPER_ARCHIVE="${L2_ARCH}" bash "${SCRIPT}" 2>&1)" || L4_RC=$?

if [[ "${L4_RC}" -ne 0 ]]; then
  leg_err "expected rc 0, got ${L4_RC}: ${L4_OUT}"
fi
assert_all_lines_prefixed "${L4_OUT}"
L4_PART2="${L2_ARCH}/2026-12-20.part2.tar.zst"
if [[ ! -f "${L4_PART2}" ]]; then
  leg_err "missing 2026-12-20.part2.tar.zst"
else
  if ! zstd -tq -- "${L4_PART2}"; then
    leg_err "zstd -tq failed on 2026-12-20.part2.tar.zst"
  fi
  L4_LIST_RC=0
  L4_LISTING="$(zstd -dc -- "${L4_PART2}" | tar -tf -)" || L4_LIST_RC=$?
  if [[ "${L4_LIST_RC}" -ne 0 ]]; then
    leg_err "failed listing 2026-12-20.part2.tar.zst"
  elif [[ "${L4_LISTING}" != "screenshot_20261220101000.jpg" ]]; then
    leg_err "part2 listing mismatch: '${L4_LISTING}'"
  fi
fi
if [[ -e "${L2_SRC}/screenshot_20261220101000.jpg" ]]; then
  leg_err "straggler file still present in source"
fi
L4_SIZE_AFTER="$(stat -c %s -- "${L2_ARCHIVE}")"
L4_SHA_LINE_AFTER="$(sha256sum -- "${L2_ARCHIVE}")"
L4_SHA_AFTER="${L4_SHA_LINE_AFTER%% *}"
if [[ "${L4_SIZE_AFTER}" != "${L4_SIZE_BEFORE}" ]]; then
  leg_err "first archive size changed (${L4_SIZE_BEFORE} -> ${L4_SIZE_AFTER})"
fi
if [[ "${L4_SHA_AFTER}" != "${L4_SHA_BEFORE}" ]]; then
  leg_err "first archive sha256 changed"
fi
end_leg "straggler-becomes-part2"

# Leg 5: verify-failure-keeps-loose-files
begin_leg
L5_SRC="${ROOT}/leg5-src"
L5_ARCH="${ROOT}/leg5-archive"
L5_BIN="${ROOT}/leg5-bin"
mkdir -p -- "${L5_SRC}" "${L5_ARCH}" "${L5_BIN}"
make_file "${L5_SRC}/screenshot_20261220100000.jpg" "initial-day1" "2026-12-20 10:00:00 UTC"

L5_SEED_RC=0
L5_SEED_OUT="$(HELPER_SOURCE="${L5_SRC}" HELPER_ARCHIVE="${L5_ARCH}" bash "${SCRIPT}" 2>&1)" || L5_SEED_RC=$?
if [[ "${L5_SEED_RC}" -ne 0 || ! -f "${L5_ARCH}/2026-12-20.tar.zst" ]]; then
  leg_err "failed seeding initial archive: rc=${L5_SEED_RC} ${L5_SEED_OUT}"
fi

make_file "${L5_SRC}/screenshot_20261220102000.jpg" "must-survive-failed-verify" "2026-12-20 10:20:00 UTC"

REAL_ZSTD="$(command -v zstd)"
cat > "${L5_BIN}/zstd" <<EOF
#!${BASH}
for arg in "\$@"; do
  case "\${arg}" in
    -t|-t*|--test)
      exit 1
      ;;
  esac
done
exec "${REAL_ZSTD}" "\$@"
EOF
chmod +x -- "${L5_BIN}/zstd"

L5_RC=0
L5_OUT="$(PATH="${L5_BIN}:${PATH}" HELPER_SOURCE="${L5_SRC}" HELPER_ARCHIVE="${L5_ARCH}" bash "${SCRIPT}" 2>&1)" || L5_RC=$?

if [[ "${L5_RC}" -ne 1 ]]; then
  leg_err "expected rc 1, got ${L5_RC}: ${L5_OUT}"
fi
assert_all_lines_prefixed "${L5_OUT}"
if [[ "${L5_OUT}" != *"VERIFY FAILED"* ]]; then
  leg_err "output missing VERIFY FAILED: ${L5_OUT}"
fi
L5_PART_COUNT="$(count_matching_files "${L5_ARCH}" '2026-12-20.part*.tar.zst')"
if [[ "${L5_PART_COUNT}" -ne 0 ]]; then
  leg_err "unexpected part archive created after verify failure"
fi
L5_TMP_COUNT="$(count_matching_files "${L5_ARCH}" '*.tmp')"
if [[ "${L5_TMP_COUNT}" -ne 0 ]]; then
  leg_err "leftover tmp file after verify failure"
fi
if [[ ! -f "${L5_SRC}/screenshot_20261220102000.jpg" ]]; then
  leg_err "loose file was deleted despite verify failure"
fi
end_leg "verify-failure-keeps-loose-files"

# Leg 6: refuses-empty-source
begin_leg
L6_ARCH="${ROOT}/leg6-archive"
mkdir -p -- "${L6_ARCH}"

L6A_RC=0
L6A_OUT="$(HELPER_SOURCE="" bash "${SCRIPT}" --archive "${L6_ARCH}" 2>&1)" || L6A_RC=$?
if [[ "${L6A_RC}" -ne 2 ]]; then
  leg_err "empty HELPER_SOURCE expected rc 2, got ${L6A_RC}: ${L6A_OUT}"
fi
assert_all_lines_prefixed "${L6A_OUT}"

L6B_RC=0
L6B_OUT="$(HELPER_SOURCE="" bash "${SCRIPT}" --source "/nonexistent/monitor365-helper-tier-missing" --archive "${L6_ARCH}" 2>&1)" || L6B_RC=$?
if [[ "${L6B_RC}" -ne 2 ]]; then
  leg_err "nonexistent --source expected rc 2, got ${L6B_RC}: ${L6B_OUT}"
fi
assert_all_lines_prefixed "${L6B_OUT}"
end_leg "refuses-empty-source"

# Leg 7: lock-held-is-a-no-op
begin_leg
L7_SRC="${ROOT}/leg7-src"
L7_ARCH="${ROOT}/leg7-archive"
mkdir -p -- "${L7_SRC}" "${L7_ARCH}"
make_file "${L7_SRC}/screenshot_20261220120000.jpg" "locked-out-frame" "2026-12-20 12:00:00 UTC"

L7_PID_FILE="${ROOT}/leg7-holder.pid"
L7_READY_FILE="${ROOT}/leg7-holder.ready"
L7_HOLDER="${ROOT}/leg7-holder.sh"
cat > "${L7_HOLDER}" <<EOF
#!${BASH}
printf '%s\n' "\$\$" > "${L7_PID_FILE}"
printf 'ready\n' > "${L7_READY_FILE}"
exec sleep 30
EOF
chmod +x -- "${L7_HOLDER}"

L7_CHILD_PID=""
flock "${L7_ARCH}/.tier.lock" "${L7_HOLDER}" &
LOCK_PID=$!

L7_WAIT_I=0
while [[ ! -s "${L7_READY_FILE}" && "${L7_WAIT_I}" -lt 100 ]]; do
  sleep 0.05
  L7_WAIT_I=$((L7_WAIT_I + 1))
done

if [[ ! -s "${L7_READY_FILE}" ]]; then
  leg_err "lock holder failed to become ready"
else
  L7_CHILD_PID="$(<"${L7_PID_FILE}")"
  L7_RC=0
  L7_OUT="$(HELPER_SOURCE="${L7_SRC}" HELPER_ARCHIVE="${L7_ARCH}" bash "${SCRIPT}" 2>&1)" || L7_RC=$?

  if [[ "${L7_RC}" -ne 0 ]]; then
    leg_err "expected rc 0 when lock held, got ${L7_RC}: ${L7_OUT}"
  fi
  assert_all_lines_prefixed "${L7_OUT}"
  if [[ "${L7_OUT}" != *"another run holds the lock"* ]]; then
    leg_err "missing lock-held message: ${L7_OUT}"
  fi
  L7_TAR_COUNT="$(count_matching_files "${L7_ARCH}" '*.tar.zst')"
  if [[ "${L7_TAR_COUNT}" -ne 0 ]]; then
    leg_err "packed archive while lock was held"
  fi
  if [[ -e "${L7_ARCH}/.last-run" ]]; then
    leg_err "wrote .last-run while lock was held"
  fi
  if [[ ! -f "${L7_SRC}/screenshot_20261220120000.jpg" ]]; then
    leg_err "source file deleted while lock was held"
  fi
fi
stop_lock_holder "${L7_CHILD_PID}"
end_leg "lock-held-is-a-no-op"

# Leg 8: stale-tmp-removed-young-kept
begin_leg
L8_SRC="${ROOT}/leg8-src"
L8_ARCH="${ROOT}/leg8-archive"
mkdir -p -- "${L8_SRC}" "${L8_ARCH}"
make_file "${L8_ARCH}/2026-12-20.tar.zst.tmp" "stale-tmp" "7 hours ago"
make_file "${L8_ARCH}/other.tmp" "young-tmp" "1 hour ago"

L8_RC=0
L8_OUT="$(HELPER_SOURCE="${L8_SRC}" HELPER_ARCHIVE="${L8_ARCH}" bash "${SCRIPT}" 2>&1)" || L8_RC=$?

if [[ "${L8_RC}" -ne 0 ]]; then
  leg_err "expected rc 0, got ${L8_RC}: ${L8_OUT}"
fi
assert_all_lines_prefixed "${L8_OUT}"
if [[ -e "${L8_ARCH}/2026-12-20.tar.zst.tmp" ]]; then
  leg_err "stale tmp older than 6h was not removed"
fi
if [[ ! -f "${L8_ARCH}/other.tmp" ]]; then
  leg_err "young tmp (1h old) was removed"
fi
if [[ "${L8_OUT}" != *"done groups=0 files=0"* ]]; then
  leg_err "expected done groups=0 files=0 in output: ${L8_OUT}"
fi
end_leg "stale-tmp-removed-young-kept"

# Leg 9: nothing-to-do
begin_leg
L9_SRC="${ROOT}/leg9-src"
L9_ARCH="${ROOT}/leg9-archive"
mkdir -p -- "${L9_SRC}" "${L9_ARCH}"
make_file "${L9_SRC}/screenshot_20261222100000.jpg" "young-only-1" "10 minutes ago"
make_file "${L9_SRC}/screenshot_20261222100500.jpg" "young-only-2" "5 minutes ago"

L9_RC=0
L9_OUT="$(HELPER_SOURCE="${L9_SRC}" HELPER_ARCHIVE="${L9_ARCH}" bash "${SCRIPT}" 2>&1)" || L9_RC=$?

if [[ "${L9_RC}" -ne 0 ]]; then
  leg_err "expected rc 0, got ${L9_RC}: ${L9_OUT}"
fi
assert_all_lines_prefixed "${L9_OUT}"
if [[ "${L9_OUT}" != *"done groups=0 files=0"* ]]; then
  leg_err "expected done groups=0 files=0: ${L9_OUT}"
fi
L9_TAR_COUNT="$(count_matching_files "${L9_ARCH}" '*.tar.zst')"
if [[ "${L9_TAR_COUNT}" -ne 0 ]]; then
  leg_err "unexpected archive created when nothing to do"
fi
L9_SRC_COUNT="$(count_matching_files "${L9_SRC}" 'screenshot_*.jpg')"
if [[ "${L9_SRC_COUNT}" -ne 2 ]]; then
  leg_err "young source files were modified (got ${L9_SRC_COUNT})"
fi
end_leg "nothing-to-do"

cleanup

if [[ "${FAILURES}" -eq 0 ]]; then
  printf 'monitor365-helper-tier fixture: ALL LEGS GREEN\n'
  exit 0
fi
printf 'monitor365-helper-tier fixture: %d FAILURE(S)\n' "${FAILURES}"
exit 1
