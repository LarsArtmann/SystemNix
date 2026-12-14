#!/usr/bin/env bash
# bench/redact-run.sh <run directory>...  -> what changed, on stdout
#
# Takes out of a run directory what identifies one physical machine: hardware
# serial numbers, the system UUID, asset tags, an OEM's strings, and the disk
# serial a run's README quotes. The pool archive keeps a run as it was
# recorded; the copy under bench/results differs from it in these values only,
# and this script is how it differs. A file that changes gets its line in
# SHA256SUMS recomputed, so `sha256sum -c SHA256SUMS` passes on the copy too.
# A second run over the same directory changes nothing. A directory under
# /mnt is refused: an archive is never edited.
set -euo pipefail

readonly MARK='<redacted>'

die() {
  echo "✗ $*" >&2
  exit 1
}

# Lines with a key that names one unit. A value that says nothing (Not
# Specified, To Be Filled By O.E.M., one repeated character) stays.
redact_dmidecode() {
  awk -v mark="$MARK" -v keep="$VALUES" '
    function says_nothing(value,   first, i) {
      if (value == "" || value == mark || value == "Not Specified") return 1
      if (value ~ /^To Be Filled By O\.E\.M\.?$/) return 1
      if (value == "Default string" || value == "None" || value == "Unknown") return 1
      if (value == "No Enclosure") return 1
      first = substr(value, 1, 1)
      for (i = 2; i <= length(value); i++) if (substr(value, i, 1) != first) return 0
      return 1
    }
    /^[ \t]*(Serial Number|UUID|Asset Tag|OEM-specific Information): / {
      key = $0
      sub(/: .*$/, ":", key)
      value = $0
      sub(/^[^:]*: */, "", value)
      if (!says_nothing(value)) {
        if (value ~ /[0-9]/) print value > keep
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
# ROTA heading, on every data row. The cell keeps its width.
redact_lsblk() {
  awk -v mark="$MARK" -v keep="$VALUES" '
    !seen_heading && /^[ \t]*NAME .*SERIAL .*ROTA/ {
      first = index($0, "SERIAL")
      after = index($0, "ROTA")
      seen_heading = 1
      print
      next
    }
    seen_heading && /^[^ \t$[]/ && first {
      cell = substr($0, first, after - first)
      if (cell ~ /[^ \t]/) {
        value = cell
        gsub(/[ \t]/, "", value)
        if (value != mark) print value > keep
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
        if (value ~ /[0-9]/) print value > keep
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

# A value the files above gave up may sit in no other file of the run.
no_leftovers() {
  local value
  while IFS= read -r value; do
    if grep -rnF -- "$value" "$1" >/dev/null 2>&1; then
      die "$1 still holds a taken-out value in another file (look for it with: grep -rnF '$value' $1); nothing more was changed"
    fi
  done <"$VALUES"
}

rewrite() {
  local run="$1" rel="$2" redactor="$3"
  [ -f "$run/$rel" ] || return 0
  "$redactor" "$run/$rel" >"$tmp/out"
  if ! cmp -s "$tmp/out" "$run/$rel"; then
    cat "$tmp/out" >"$run/$rel"
    changed+=("$rel")
  fi
}

refresh_sum() {
  local run="$1" rel="$2" stored
  # The list names files as ./path (find . | xargs sha256sum) and covers what
  # the run wrote; a README added afterwards is not in it, so there is no line to refresh.
  stored="$(awk -v rel="$rel" '$2 == rel || $2 == "./" rel { print $2 }' "$run/SHA256SUMS")"
  [ -n "$stored" ] || return 0
  [ "$(printf '%s\n' "$stored" | wc -l)" -eq 1 ] ||
    die "SHA256SUMS of $run names $rel more than once; its lines were not touched"
  awk -v path="$stored" -v line="$(cd "$run" && sha256sum "$stored")" '$2 == path { print line; next } { print }' "$run/SHA256SUMS" >"$tmp/sums"
  cat "$tmp/sums" >"$run/SHA256SUMS"
}

redact_run() {
  local run="$1"
  [ -d "$run" ] || die "$run is not a directory"
  case "$(realpath -m -- "$run")" in
  /mnt/*)
    die "$run is under /mnt: an archive keeps a run as it was recorded. Copy the run out of the archive first"
    ;;
  esac
  [ -f "$run/README.md" ] && [ -f "$run/manifest.tsv" ] && [ -f "$run/SHA256SUMS" ] ||
    die "$run is not a run directory (README.md, manifest.tsv and SHA256SUMS): nothing was changed"
  changed=()
  : >"$VALUES"
  rewrite "$run" environment/dmidecode.txt redact_dmidecode
  rewrite "$run" environment/lsblk.txt redact_lsblk
  rewrite "$run" environment/lshw.json redact_lshw
  rewrite "$run" README.md redact_readme
  no_leftovers "$run"
  if [ ${#changed[@]} -eq 0 ]; then
    echo "$run: nothing to redact"
    return 0
  fi
  local rel
  for rel in "${changed[@]}"; do refresh_sum "$run" "$rel"; done
  echo "$run: took the identifiers out of ${#changed[@]} file(s): ${changed[*]}"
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
