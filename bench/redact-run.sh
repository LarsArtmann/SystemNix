#!/usr/bin/env bash
# bench/redact-run.sh <run directory>...  -> what changed, on stdout
#
# Takes out of a run directory what identifies one physical machine: hardware
# serial numbers, the system UUID, asset tags, an OEM's own strings and
# fields, and the disk serial a run's README quotes. The pool archive keeps a
# run as it was recorded; the copy under bench/results differs from it in
# these values only, and this script is how it differs. A file that changes
# gets its line in SHA256SUMS recomputed, so `sha256sum -c SHA256SUMS` passes
# on the copy too. A second run over the same directory changes nothing.
# Nothing is written before the pass is sure to end well: a taken-out value
# that sits in a file this script does not know stops it, with the directory
# as it was. A directory under /mnt is refused: an archive is never edited.
set -euo pipefail

# Columns are counted in bytes, whatever locale the caller has: lsblk's table
# is ASCII where it matters.
export LC_ALL=C

readonly MARK='<redacted>'

die() {
  echo "✗ $*" >&2
  exit 1
}

# A value that says nothing (Not Specified, To Be Filled By O.E.M., one
# repeated character) is no identifier and stays where it is.
readonly SAYS_NOTHING='
  function says_nothing(value,   first, i) {
    if (value == "" || value == mark || value == "Not Specified") return 1
    if (value ~ /^To Be Filled By O\.E\.M\.?$/) return 1
    if (value == "Default string" || value == "None" || value == "Unknown") return 1
    if (value == "No Enclosure") return 1
    first = substr(value, 1, 1)
    for (i = 2; i <= length(value); i++) if (substr(value, i, 1) != first) return 0
    return 1
  }'

# Lines with a key that names one unit.
redact_dmidecode() {
  awk -v mark="$MARK" -v keep="$VALUES" "$SAYS_NOTHING"$'\n''
    /^[ \t]*(Serial Number|UUID|Asset Tag|OEM-specific Information): / {
      key = $0
      sub(/: .*$/, ":", key)
      value = $0
      sub(/^[^:]*: */, "", value)
      if (!says_nothing(value)) {
        if (value ~ /[0-9]/ && length(value) >= 5) print value >> keep
        $0 = key " " mark
      }
      print
      next
    }
    /^[ \t]*String [0-9]+: ./ {
      key = $0
      sub(/: .*$/, ":", key)
      print key " " mark
      next
    }
    { print }
  ' "$1"
}

# One column of a fixed-width table: the cell between the SERIAL and the
# ROTA heading, on every row of a whole device. The cell keeps its width. A
# partition's row opens with a tree glyph and carries no serial.
redact_lsblk() {
  awk -v mark="$MARK" -v keep="$VALUES" "$SAYS_NOTHING"$'\n''
    !seen_heading && /^[ \t]*NAME .*SERIAL .*ROTA/ {
      first = index($0, "SERIAL")
      after = index($0, "ROTA")
      seen_heading = 1
      print
      next
    }
    seen_heading && /^[a-z]/ && first {
      cell = substr($0, first, after - first)
      value = cell
      gsub(/[ \t]/, "", value)
      if (!says_nothing(value)) {
        if (value ~ /[0-9]/ && length(value) >= 5) print value >> keep
        pad = after - first - length(mark)
        $0 = substr($0, 1, first - 1) mark (pad > 0 ? sprintf("%" pad "s", "") : "") substr($0, after)
      }
      print
      next
    }
    { print }
  ' "$1"
}

# The same two keys in lshw's JSON, as strings. A serial that is a MAC
# address is a port, not a unit, and stays (the configuration publishes it).
redact_lshw() {
  awk -v mark="$MARK" -v keep="$VALUES" '
    function is_mac(value) {
      return value ~ /^[0-9a-f:]+$/ && length(value) == 17 && gsub(/:/, ":", value) == 5
    }
    /^[ \t]*"(serial|uuid)" : "/ {
      comma = ($0 ~ /,[ \t]*$/) ? "," : ""
      match($0, /^[ \t]*"[a-z]+" : /)
      value = substr($0, RLENGTH + 1)
      sub(/,[ \t]*$/, "", value)
      gsub(/^"|"$/, "", value)
      if (!is_mac(value)) {
        if (value ~ /[0-9]/ && length(value) >= 5) print value >> keep
        $0 = substr($0, 1, RLENGTH) "\"" mark "\"" comma
      }
    }
    { print }
  ' "$1"
}

# What a README quotes as a serial: serial `...`.
redact_readme() {
  awk -v mark="$MARK" '
    {
      out = ""
      rest = $0
      while ((i = index(rest, "serial `")) > 0) {
        tail = substr(rest, i + 8)
        j = index(tail, "`")
        if (j == 0) break
        out = out substr(rest, 1, i + 7) mark "`"
        rest = substr(tail, j + 1)
      }
      print out rest
    }
  ' "$1"
}

# A value the files above give up may sit in no other file of the run. Only
# values that can be searched for are collected: five characters or more,
# with a digit in them.
no_leftovers() {
  local run="$1" value file
  [ -s "$VALUES" ] || return 0
  while IFS= read -r value; do
    while IFS= read -r file; do
      case "$file" in
      "$run/README.md" | "$run/environment/dmidecode.txt" | "$run/environment/lsblk.txt" | "$run/environment/lshw.json") continue ;;
      esac
      if grep -q -F -e "$value" -- "$file"; then
        die "$file still holds a value this script takes out elsewhere. Take it out there first, by hand or by teaching this script that file, then run again. The search: grep -nF '$value' $file. Nothing was changed"
      fi
    done < <(find "$run" -type f | sort)
  done <"$VALUES"
}

refresh_sum() {
  local run="$1" rel="$2" stored
  # The list names files as ./path (find . | xargs sha256sum) and covers what
  # the run wrote; a README added afterwards is not in it, so there is no line to refresh.
  stored="$(awk -v rel="$rel" '$2 == rel || $2 == "./" rel { print $2 }' "$run/SHA256SUMS")"
  [ -n "$stored" ] || return 0
  awk -v path="$stored" -v line="$(cd "$run" && sha256sum "$stored")" '$2 == path { print line; next } { print }' "$run/SHA256SUMS" >"$tmp/sums"
  cat "$tmp/sums" >"$run/SHA256SUMS"
}

redact_run() {
  local run="${1%/}" rel redactor n=0
  local -a changed=()
  case "$(realpath -m -- "$run")" in
  /mnt/*)
    die "$run is under /mnt: an archive keeps a run as it was recorded. Copy the run out of the archive first"
    ;;
  esac
  [ -d "$run" ] || die "$run is not a directory"
  [ -f "$run/README.md" ] && [ -f "$run/manifest.tsv" ] && [ -f "$run/SHA256SUMS" ] ||
    die "$run is not a run directory (README.md, manifest.tsv and SHA256SUMS): nothing was changed"
  : >"$VALUES"
  # Each redacted file is made beside the run first and written only once
  # the whole pass is sure (no_leftovers).
  while [ "$n" -lt 4 ]; do
    case "$n" in
    0) rel=environment/dmidecode.txt redactor=redact_dmidecode ;;
    1) rel=environment/lsblk.txt redactor=redact_lsblk ;;
    2) rel=environment/lshw.json redactor=redact_lshw ;;
    3) rel=README.md redactor=redact_readme ;;
    esac
    n=$((n + 1))
    [ -f "$run/$rel" ] || continue
    "$redactor" "$run/$rel" >"$tmp/$n"
    # A redactor that answers nothing would empty the file (seen 2026-12-14:
    # awk takes one program text, and took the rules of a second for a file).
    if [ -s "$run/$rel" ] && [ ! -s "$tmp/$n" ]; then
      die "the redaction of $rel produced an empty file; nothing was changed"
    fi
    if ! cmp -s "$tmp/$n" "$run/$rel"; then changed+=("$n $rel"); fi
  done
  no_leftovers "$run"
  if [ ${#changed[@]} -eq 0 ]; then
    echo "$run: nothing to redact"
    return 0
  fi
  # And a file the list names twice would stop the pass half way through.
  local entry names=()
  for entry in "${changed[@]}"; do
    rel="${entry#* }"
    [ "$(awk -v rel="$rel" '$2 == rel || $2 == "./" rel' "$run/SHA256SUMS" | wc -l)" -le 1 ] ||
      die "SHA256SUMS of $run names $rel more than once; nothing was changed"
  done
  for entry in "${changed[@]}"; do
    n="${entry%% *}"
    rel="${entry#* }"
    cat "$tmp/$n" >"$run/$rel"
    refresh_sum "$run" "$rel"
    names+=("$rel")
  done
  echo "$run: took the identifiers out of ${#changed[@]} file(s): ${names[*]}"
}

[ $# -ge 1 ] || {
  echo "usage: bench/redact-run.sh <run directory>..." >&2
  exit 2
}
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
VALUES="$tmp/values"
for run in "$@"; do
  redact_run "$run"
done
