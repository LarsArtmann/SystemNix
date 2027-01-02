#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

readonly PREFIX="monitor365-helper-tier"
readonly FILENAME_REGEX='^screenshot_[0-9]+\.jpg$'
readonly STALE_TMP_MINUTES=360

DRY_RUN=0
SOURCE=""
ARCHIVE=""
SOURCE_SET=0
ARCHIVE_SET=0
WORK_DIR=""

log() {
  printf -- '%s: %s\n' "${PREFIX}" "${1}"
}

log_err() {
  printf -- '%s: ERROR: %s\n' "${PREFIX}" "${1}" >&2
}

die() {
  log_err "${1}"
  exit "${2}"
}

usage() {
  cat <<'EOF'
monitor365-helper-tier: Usage: monitor365-helper-tier [--dry-run] [--source DIR] [--archive DIR]
monitor365-helper-tier: Environment defaults: HELPER_SOURCE, HELPER_ARCHIVE, MIN_AGE_MINUTES=120
EOF
}

cleanup() {
  if [[ -n "${WORK_DIR}" && -d "${WORK_DIR}" ]]; then
    rm -rf -- "${WORK_DIR:?}"
  fi
}

parse_args() {
  while [[ "$#" -gt 0 ]]; do
    case "${1}" in
      -h|--help)
        usage
        exit 0
        ;;
      --dry-run)
        DRY_RUN=1
        shift
        ;;
      --source)
        if [[ "$#" -lt 2 ]]; then
          log_err "missing value for --source"
          usage >&2
          exit 2
        fi
        SOURCE="${2}"
        SOURCE_SET=1
        shift 2
        ;;
      --source=*)
        SOURCE="${1#--source=}"
        SOURCE_SET=1
        shift
        ;;
      --archive)
        if [[ "$#" -lt 2 ]]; then
          log_err "missing value for --archive"
          usage >&2
          exit 2
        fi
        ARCHIVE="${2}"
        ARCHIVE_SET=1
        shift 2
        ;;
      --archive=*)
        ARCHIVE="${1#--archive=}"
        ARCHIVE_SET=1
        shift
        ;;
      *)
        log_err "unknown option: ${1}"
        usage >&2
        exit 2
        ;;
    esac
  done
}

validate_config() {
  if [[ "${SOURCE_SET}" -eq 0 ]]; then
    SOURCE="${HELPER_SOURCE:-}"
  fi
  if [[ "${ARCHIVE_SET}" -eq 0 ]]; then
    ARCHIVE="${HELPER_ARCHIVE:-}"
  fi

  if [[ -z "${SOURCE}" ]]; then
    die "source directory is empty (set --source or HELPER_SOURCE)" 2
  fi
  if [[ -z "${ARCHIVE}" ]]; then
    die "archive directory is empty (set --archive or HELPER_ARCHIVE)" 2
  fi

  MIN_AGE_MINUTES="${MIN_AGE_MINUTES:-120}"
  if [[ ! "${MIN_AGE_MINUTES}" =~ ^[0-9]+$ ]]; then
    die "MIN_AGE_MINUTES must match ^[0-9]+$, got: ${MIN_AGE_MINUTES}" 2
  fi

  if [[ ! -d "${SOURCE}" ]]; then
    die "source is not a directory: ${SOURCE}" 2
  fi
  if [[ ! -d "${ARCHIVE}" ]]; then
    die "archive directory does not exist: ${ARCHIVE}" 2
  fi
  if [[ ! -w "${ARCHIVE}" ]]; then
    die "archive directory is not writable: ${ARCHIVE}" 2
  fi

  SOURCE="$(cd -- "${SOURCE:?}" && pwd)" || die "cannot resolve source directory: ${SOURCE}" 1
  ARCHIVE="$(cd -- "${ARCHIVE:?}" && pwd)" || die "cannot resolve archive directory: ${ARCHIVE}" 1
}

remove_stale_tmps() {
  local stale_list="${1}"
  local stale
  # Only clear leftovers older than 6 hours so partial files from a recent killed
  # run remain visible for inspection and never collide with an active run.
  find "${ARCHIVE:?}" -mindepth 1 -maxdepth 1 -type f -name '*.tmp' \
    -mmin "+${STALE_TMP_MINUTES}" -print0 > "${stale_list:?}" \
    || die "failed scanning stale tmp files in ${ARCHIVE}" 1

  while IFS= read -r -d '' stale; do
    log "removing stale tmp: ${stale}"
    rm -f -- "${stale:?}" || die "failed removing stale tmp: ${stale}" 1
  done < "${stale_list:?}"
}

choose_archive_name() {
  local day="${1}"
  local candidate="${day}.tar.zst"
  local part=2

  if [[ -e "${ARCHIVE:?}/${candidate}" || -L "${ARCHIVE:?}/${candidate}" ]]; then
    candidate="${day}.part${part}.tar.zst"
    while [[ -e "${ARCHIVE:?}/${candidate}" || -L "${ARCHIVE:?}/${candidate}" ]]; do
      part=$((part + 1))
      candidate="${day}.part${part}.tar.zst"
    done
  fi

  printf -- '%s\n' "${candidate}"
}

main() {
  parse_args "$@"
  validate_config

  local lock_file="${ARCHIVE:?}/.tier.lock"
  exec 9>"${lock_file:?}"
  if ! flock -n 9; then
    log "another run holds the lock, nothing done"
    exit 0
  fi

  WORK_DIR="$(mktemp -d)" || die "failed creating temporary work directory" 1
  if [[ "${WORK_DIR}" != /* ]]; then
    WORK_DIR="${PWD}/${WORK_DIR}"
  fi
  trap cleanup EXIT

  if [[ "${DRY_RUN}" -eq 0 ]]; then
    remove_stale_tmps "${WORK_DIR:?}/stale.list"
  fi

  local count_file="${WORK_DIR:?}/count.txt"
  local raw_table="${WORK_DIR:?}/raw.tsv"
  local table="${WORK_DIR:?}/table.tsv"
  local dates_file="${WORK_DIR:?}/dates.txt"
  local day_rows="${WORK_DIR:?}/day.tsv"
  local list_file="${WORK_DIR:?}/list.txt"
  local sorted_list="${WORK_DIR:?}/list.sorted"
  local verify_list="${WORK_DIR:?}/verify.sorted"

  find "${SOURCE:?}" -mindepth 1 -maxdepth 1 -printf '.\n' > "${count_file:?}" \
    || die "failed scanning source directory: ${SOURCE}" 1
  local total_entries
  total_entries="$(wc -l < "${count_file:?}")" || die "failed counting entries in ${SOURCE}" 1
  total_entries="${total_entries//[[:space:]]/}"

  find "${SOURCE:?}" -mindepth 1 -maxdepth 1 -type f -regextype posix-extended \
    -regex '.*/screenshot_[0-9]+\.jpg$' -printf '.\n' > "${count_file:?}" \
    || die "failed scanning matching files in: ${SOURCE}" 1
  local total_matching
  total_matching="$(wc -l < "${count_file:?}")" || die "failed counting matching files in ${SOURCE}" 1
  total_matching="${total_matching//[[:space:]]/}"

  find "${SOURCE:?}" -mindepth 1 -maxdepth 1 -type f -regextype posix-extended \
    -regex '.*/screenshot_[0-9]+\.jpg$' -mmin +"${MIN_AGE_MINUTES:?}" \
    -printf '%TY-%Tm-%Td\t%s\t%f\n' > "${raw_table:?}" \
    || die "failed scanning candidate files in: ${SOURCE}" 1

  local candidate_count=0
  local day fsize fname
  while IFS=$'\t' read -r day fsize fname; do
    [[ -z "${day}" ]] && continue
    if [[ ! "${fname}" =~ ${FILENAME_REGEX} ]]; then
      die "candidate failed filename validation: ${fname}" 2
    fi
    if [[ ! "${fsize}" =~ ^[0-9]+$ ]]; then
      die "unexpected non-numeric size for ${fname}: ${fsize}" 1
    fi
    printf -- '%s\t%s\t%s\n' "${day}" "${fsize}" "${fname}"
    candidate_count=$((candidate_count + 1))
  done < "${raw_table:?}" > "${table:?}"

  local ignored=$((total_entries - total_matching))
  local skipped_young=$((total_matching - candidate_count))
  if [[ "${ignored}" -lt 0 ]]; then
    ignored=0
  fi
  if [[ "${skipped_young}" -lt 0 ]]; then
    skipped_young=0
  fi

  if [[ "${candidate_count}" -gt 0 ]]; then
    LC_ALL=C sort -t $'\t' -k1,1 -k3,3 -o "${table:?}" -- "${table:?}" \
      || die "failed sorting candidate table" 1
    cut -f1 -- "${table:?}" | uniq > "${dates_file:?}" \
      || die "failed extracting date groups" 1
  else
    : > "${dates_file:?}"
  fi

  local total_groups=0
  local total_files=0
  local total_source_bytes=0
  local total_archive_bytes=0
  local archive_name group_files group_bytes tmp_file final_file archive_size
  local _d _name verify_ok

  while IFS= read -r day; do
    [[ -z "${day}" ]] && continue
    grep -F -- "${day}"$'\t' "${table:?}" > "${day_rows:?}" \
      || die "failed extracting entries for ${day}" 1

    group_files=0
    group_bytes=0
    while IFS=$'\t' read -r _d fsize fname; do
      if [[ ! "${fname}" =~ ${FILENAME_REGEX} ]]; then
        die "refusing unexpected filename in group ${day}: ${fname}" 2
      fi
      printf -- '%s\n' "${fname}"
      group_files=$((group_files + 1))
      group_bytes=$((group_bytes + fsize))
    done < "${day_rows:?}" > "${list_file:?}"

    archive_name="$(choose_archive_name "${day}")"

    if [[ "${DRY_RUN}" -eq 1 ]]; then
      log "would pack ${group_files} files (${group_bytes} bytes) -> ${archive_name}"
      total_groups=$((total_groups + 1))
      total_files=$((total_files + group_files))
      total_source_bytes=$((total_source_bytes + group_bytes))
      continue
    fi

    LC_ALL=C sort -o "${sorted_list:?}" -- "${list_file:?}" \
      || die "failed sorting file list for ${archive_name}" 1

    tmp_file="${ARCHIVE:?}/${archive_name}.tmp"
    final_file="${ARCHIVE:?}/${archive_name}"

    # Consecutive screenshots are byte-near-identical; --long=27 (128 MiB window)
    # spans hundreds of frames for ~20x deduplication vs ~2x without, while level 10
    # keeps daily CPU time modest.
    if ! (cd -- "${SOURCE:?}" && tar -cf - --verbatim-files-from -T "${sorted_list:?}") \
      | zstd -q -10 --long=27 -c > "${tmp_file:?}"; then
      rm -f -- "${tmp_file:?}"
      die "packing failed for ${archive_name}: loose files kept" 1
    fi

    # Verify archive integrity and exact member list before renaming or deleting
    # any loose originals, because removed screenshots cannot be recovered.
    verify_ok=1
    if ! zstd -tq -- "${tmp_file:?}"; then
      verify_ok=0
    fi

    if [[ "${verify_ok}" -eq 1 ]]; then
      if ! (zstd -dc -- "${tmp_file:?}" | tar -tf - | LC_ALL=C sort > "${verify_list:?}"); then
        verify_ok=0
      elif ! diff -q -- "${sorted_list:?}" "${verify_list:?}" >/dev/null 2>&1; then
        verify_ok=0
      fi
    fi

    if [[ "${verify_ok}" -eq 0 ]]; then
      rm -f -- "${tmp_file:?}"
      log_err "VERIFY FAILED for ${archive_name}: loose files kept"
      exit 1
    fi

    if ! mv -f -- "${tmp_file:?}" "${final_file:?}"; then
      rm -f -- "${tmp_file:?}"
      die "failed moving ${tmp_file} to ${final_file}: loose files kept" 1
    fi

    # Make the archive durable before any original is unlinked: the originals
    # are the only other copy, and a power loss must not take the archive's
    # data while it was still only in the page cache.
    sync -f -- "${final_file:?}" "${ARCHIVE:?}" \
      || die "failed flushing ${final_file} to disk: loose files kept" 1

    # Re-check every line against the strict basename pattern right before unlink
    # so no glob, path separator, or unrelated file can ever be deleted.
    while IFS= read -r _name; do
      if [[ ! "${_name}" =~ ${FILENAME_REGEX} ]]; then
        die "refusing to remove unexpected filename: ${_name}" 2
      fi
      rm -f -- "${SOURCE:?}/${_name:?}" || die "failed removing archived source file: ${_name}" 1
    done < "${sorted_list:?}"

    archive_size="$(stat -c %s -- "${final_file:?}")" \
      || die "failed reading size of ${final_file}" 1
    archive_size="${archive_size//[[:space:]]/}"

    log "packed ${group_files} files (${group_bytes} bytes) -> ${archive_name} (${archive_size} bytes)"
    total_groups=$((total_groups + 1))
    total_files=$((total_files + group_files))
    total_source_bytes=$((total_source_bytes + group_bytes))
    total_archive_bytes=$((total_archive_bytes + archive_size))
  done < "${dates_file:?}"

  local summary="done groups=${total_groups} files=${total_files} source-bytes=${total_source_bytes} archive-bytes=${total_archive_bytes} skipped-young=${skipped_young} ignored=${ignored}"

  if [[ "${DRY_RUN}" -eq 1 ]]; then
    log "${summary} (dry-run)"
  else
    local last_run_tmp="${ARCHIVE:?}/.last-run.tmp"
    local last_run="${ARCHIVE:?}/.last-run"
    printf -- '%s\n' "${summary}" > "${last_run_tmp:?}" \
      || die "failed writing ${last_run_tmp}" 1
    mv -f -- "${last_run_tmp:?}" "${last_run:?}" \
      || die "failed updating ${last_run}" 1
    log "${summary}"
  fi
}

main "$@"
