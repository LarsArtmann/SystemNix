#!/usr/bin/env bash
# bench/redact-run.sh <run directory>...  -> what changed, on stdout
#
# Takes out of a run directory what identifies one physical machine: hardware
# serial numbers, the system UUID, asset tags, an OEM's own strings and
# fields, the disk serial a run's README quotes, and the board's serial number
# that /proc/cpuinfo prints where there is no DMI table. The pool archive keeps
# a run as it was recorded; the copy under bench/results differs from it in
# these values only, and this script is how it differs. A file that changes
# gets its line in SHA256SUMS recomputed, so `sha256sum -c SHA256SUMS` passes
# on the copy too. A second run over the same directory changes nothing.
# Nothing is written before the pass is sure to end well: a taken-out value
# that would sit in any file of the run afterwards, in a form this script
# does not replace, stops it, with the directory as it was. A directory
# under /mnt is refused: an archive is never edited.
set -euo pipefail

# Columns are counted in bytes, whatever locale the caller has: lsblk's table
# is ASCII where it matters.
export LC_ALL=C

readonly MARK='<redacted>'

die() {
  echo "✗ $*" >&2
  exit 1
}

# A line of a CRLF file keeps its CR: it is taken off before a rule reads the
# line, and every print puts it back.
# Awk program text, read by awk and not by this shell.
# shellcheck disable=SC2016
readonly STRIP_CR='{
  cr = ""
  if ($0 ~ /\r$/) { cr = "\r"; sub(/\r$/, "") }
}'

# A value that says nothing (Not Specified, To Be Filled By O.E.M., one
# repeated character, the mark itself or its head) is no identifier and stays.
# Only a value that can be searched for is collected: five characters or more,
# with a digit in them.
readonly SAYS_NOTHING='
  function says_nothing(value,   first, i) {
    if (value == "" || value == mark || value == "Not Specified") return 1
    if (substr(mark, 1, length(value) - 1) ">" == value) return 1
    if (value ~ /^To Be Filled By O\.E\.M\.?$/) return 1
    if (value == "Default string" || value == "None" || value == "Unknown") return 1
    if (value == "No Enclosure") return 1
    first = substr(value, 1, 1)
    for (i = 2; i <= length(value); i++) if (substr(value, i, 1) != first) return 0
    return 1
  }
  function keep_value(value) {
    if (value ~ /[0-9]/ && length(value) >= 5) print value >> keep
  }'

# Lines with a key that names one unit, and the OEM's own strings.
redact_dmidecode() {
  awk -v mark="$MARK" -v keep="$VALUES" "$STRIP_CR"$'\n'"$SAYS_NOTHING"$'\n''
    /^[ \t]*(Serial Number|UUID|Asset Tag|OEM-specific Information|String [0-9]+): / {
      key = $0
      sub(/: .*$/, ":", key)
      value = $0
      sub(/^[^:]*: */, "", value)
      if (!says_nothing(value)) {
        keep_value(value)
        $0 = key " " mark
      }
      print $0 cr
      next
    }
    { print $0 cr }
  ' "$1"
}

# One column of a fixed-width table: the cell between the SERIAL and the
# ROTA heading, on every row of a whole device. The cell keeps its width: a
# column too narrow for the mark and a separating space gets the mark'"'"'s head,
# cut to leave that one space. A
# partition'"'"'s row opens with a tree glyph and carries no serial.
redact_lsblk() {
  awk -v mark="$MARK" -v keep="$VALUES" "$STRIP_CR"$'\n'"$SAYS_NOTHING"$'\n''
    !seen_heading && /^[ \t]*NAME .*SERIAL .*ROTA/ {
      first = index($0, "SERIAL")
      after = index($0, "ROTA")
      seen_heading = 1
      print $0 cr
      next
    }
    seen_heading && /^[a-z]/ && first {
      width = after - first
      value = substr($0, first, width)
      gsub(/[ \t]/, "", value)
      if (!says_nothing(value)) {
        keep_value(value)
        text = (width > length(mark)) ? mark : substr(mark, 1, width - 2) ">"
        pad = width - length(text)
        $0 = substr($0, 1, first - 1) text (pad > 0 ? sprintf("%" pad "s", "") : "") substr($0, after)
      }
      print $0 cr
      next
    }
    { print $0 cr }
  ' "$1"
}

# The same two keys in lshw's JSON, as strings. A serial that is a MAC
# address is a port, not a unit, and stays (the configuration publishes it).
redact_lshw() {
  awk -v mark="$MARK" -v keep="$VALUES" "$STRIP_CR"$'\n'"$SAYS_NOTHING"$'\n''
    function is_mac(value) {
      return value ~ /^[0-9a-f:]+$/ && length(value) == 17 && gsub(/:/, ":", value) == 5
    }
    /^[ \t]*"(serial|uuid)" : "/ {
      comma = ($0 ~ /,[ \t]*$/) ? "," : ""
      match($0, /^[ \t]*"[a-z]+" : /)
      value = substr($0, RLENGTH + 1)
      sub(/,[ \t]*$/, "", value)
      gsub(/^"|"$/, "", value)
      if (!is_mac(value) && !says_nothing(value)) {
        keep_value(value)
        $0 = substr($0, 1, RLENGTH) "\"" mark "\"" comma
      }
    }
    { print $0 cr }
  ' "$1"
}

# The serial number of a board without a DMI table, as /proc/cpuinfo prints it
# on a single-board computer: one line after the processors, Serial and its
# value. Model and Revision next to it say what the board is, not which one.
redact_cpuinfo() {
  awk -v mark="$MARK" -v keep="$VALUES" "$STRIP_CR"$'\n'"$SAYS_NOTHING"$'\n''
    /^[ \t]*Serial[ \t]*: *[^ \t]/ {
      key = $0
      sub(/:[ \t]*[^ \t].*$/, ":", key)
      value = $0
      sub(/^[^:]*:[ \t]*/, "", value)
      sub(/[ \t]+$/, "", value)
      if (!says_nothing(value)) {
        keep_value(value)
        $0 = key " " mark
      }
      print $0 cr
      next
    }
    { print $0 cr }
  ' "$1"
}

# What a README quotes as a serial: serial `...`.
redact_readme() {
  awk -v mark="$MARK" "$STRIP_CR"$'\n''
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
      print out rest cr
    }
  ' "$1"
}

# A value the files above give up may sit in no file of the run afterwards.
# The five files are searched as this pass would leave them (their staged
# copies), so a form this script does not replace in one of them stops the
# pass too.
no_leftovers() {
  local run="$1" value file look held
  [ -s "$VALUES" ] || return 0
  while IFS= read -r value; do
    while IFS= read -r file; do
      look="$file"
      held="still holds a value this script takes out elsewhere. Take it out there, by hand or by teaching this script that file, then run again"
      case "$file" in
      "$run/environment/dmidecode.txt") look="$tmp/1" ;;
      "$run/environment/lsblk.txt") look="$tmp/2" ;;
      "$run/environment/lshw.json") look="$tmp/3" ;;
      "$run/README.md") look="$tmp/4" ;;
      "$run/environment/cpuinfo.txt") look="$tmp/5" ;;
      esac
      if [ "$look" != "$file" ]; then
        held="would still hold a value this script takes out elsewhere, in a form this script does not replace. Take it out of that file by hand, then run again"
      fi
      if grep -q -F -e "$value" -- "$look"; then
        die "$file $held. The search: grep -nF '$value' $file. Nothing was changed"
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
  replace "$run/SHA256SUMS" "$tmp/sums"
}

# A file gives way to its new content by a rename, never by a write into it:
# a write that fails halfway would leave the file cut, and the rename leaves
# it as it was. The new file takes the old one's mode.
replace() {
  NEW="$1.redact-new"
  install -m "$(stat -c %a "$1")" "$2" "$NEW"
  mv -f "$NEW" "$1"
  NEW=''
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
  while [ "$n" -lt 5 ]; do
    case "$n" in
    0) rel=environment/dmidecode.txt redactor=redact_dmidecode ;;
    1) rel=environment/lsblk.txt redactor=redact_lsblk ;;
    2) rel=environment/lshw.json redactor=redact_lshw ;;
    3) rel=README.md redactor=redact_readme ;;
    4) rel=environment/cpuinfo.txt redactor=redact_cpuinfo ;;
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
    replace "$run/$rel" "$tmp/$n"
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
NEW=''
trap 'rm -rf "$tmp"; [ -z "$NEW" ] || rm -f -- "$NEW"' EXIT
VALUES="$tmp/values"
for run in "$@"; do
  redact_run "$run"
done
