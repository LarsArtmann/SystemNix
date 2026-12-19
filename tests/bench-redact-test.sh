#!/usr/bin/env bash
# bench/redact-run.sh on made-up run directories (tests/test-bench-redact.nix):
# what it takes out, what it leaves, that the checksum list still passes,
# that a second pass changes nothing, and what it refuses.
#
# Every line starts with ok or FAIL. The exit code is 0 only when nothing
# failed.
set -uo pipefail

# Bytes, not characters, as in the script: the build sandbox has no UTF-8 locale.
export LC_ALL=C

# The script sits beside this test in the tree; the build sandbox names its copy.
redactScript="${redactScript:-$(dirname "${BASH_SOURCE[0]}")/../bench/redact-run.sh}"
[ -f "$redactScript" ] || {
  echo "FAIL  the redaction script was not found at $redactScript (set redactScript)"
  exit 1
}
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mark='<redacted>'

# The build sandbox has no /usr/bin/env: the script runs with the bash of
# here, the one a user's PATH gives it.
script="$tmp/redact-run.sh"
sed "1s|^#!/usr/bin/env bash\$|#!$(command -v bash)|" "$redactScript" >"$script"
chmod +x "$script"

failures=0
passes=0
check() {
  local name="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    echo "ok    $name"
    passes=$((passes + 1))
  else
    echo "FAIL  $name"
    failures=$((failures + 1))
  fi
}
holds() { grep -rqe "$1" "$2"; }
lacks() { ! grep -rqe "$1" "$2"; }
sums_pass() { (cd "$1" && sha256sum --quiet -c SHA256SUMS); }
digest() { (cd "$1" && find . -type f | sort | xargs sha256sum | sha256sum); }
# Every row of a whole device carries its ROTA digit where the heading has
# ROTA. There are two such rows in the fixture.
rota_lines_up() {
  awk 'NR == 2 { column = index($0, "ROTA") }
    NR > 2 && /^[a-z]/ && NF { rows++; rest = substr($0, column); if (rest !~ /^[01] +[a-z]* *$/) off++ }
    END { exit !(off == 0 && rows == 2) }' "$1"
}

# lshw's file opens with the command it ran and closes with the exit line;
# the JSON is what lies between.
lshw_json_parses() { sed '1d;$d' "$1" | jq -e '.children[1].serial == "<redacted>"'; }

# One pass of the script. What it said is printed when it did not exit with
# the expected code: a failure is read where it happened.
redact() {
  local want="$1"
  shift
  "$script" "$@" >"$out" 2>&1
  rc=$?
  [ "$rc" -eq "$want" ] || sed 's/^/      /' "$out"
}

# The checksum list as the archive makes it: over what the run wrote, which
# does not include the list itself nor a README written afterwards.
list_sums() {
  local run="$1"
  (cd "$run" && find . -type f ! -name SHA256SUMS ! -name README.md | sort | xargs sha256sum) >"$tmp/sums"
  cat "$tmp/sums" >"$run/SHA256SUMS"
}

# A run as the runner and the archive leave it: the environment snapshot with
# its checksum list, and a README written afterwards.
make_run() {
  local run="$1"
  mkdir -p "$run/environment"
  printf 'test\tcategory\nsysbench-cpu-1\tcpu\n' >"$run/manifest.tsv"
  {
    echo '$ lsblk -o NAME,SIZE,TYPE,FSTYPE,MODEL,SERIAL,ROTA,TRAN'
    row() { printf '%-10s%7s %-5s %-8s %-26s %-16s %-5s %s\n' "$@"; }
    row NAME SIZE TYPE FSTYPE MODEL SERIAL ROTA TRAN
    row sda 465.8G disk '' 'Samsung SSD 850 EVO 500GB' S21JNXABCD1234A 0 sata
    # The tree glyph is two columns wide: it goes in after the columns are set.
    row '+-sda1' 1G part vfat '' '' 0 ''
    row sdb 116.6G disk iso9660 'SanDisk 3.2 Gen1' A200447030F43524 1 usb
    echo '[exit 0]'
  } >"$tmp/lsblk"
  sed 's/^+-/├─/' "$tmp/lsblk" >"$run/environment/lsblk.txt"
  awk '{ sub(/^    /, "\t"); print }' >"$run/environment/dmidecode.txt" <<'EOF'
Handle 0x0004, DMI type 1, 27 bytes
System Information
    Manufacturer: Dell Inc.
    Product Name: Latitude E5450
    Serial Number: 8ABC123
    UUID: 4C4C4544-0042-5A10-8038-B1C04F4D3532
    SKU Number: 06E5

Handle 0x0011, DMI type 11, 5 bytes
OEM Strings
    String 1: Dell System
    String 2: 1[03]
    String 3: 8ABC123[4]

Handle 0x0013, DMI type 203, 14 bytes
OEM-specific Type
    OEM-specific Information: 0x03AB0001

Handle 0x1100, DMI type 17, 40 bytes
Memory Device
    Serial Number: 0000
    Asset Tag: To Be Filled By O.E.M
    Part Number: HMA41GS6AFR8N-TD

Handle 0x0034, DMI type 3, 24 bytes
Chassis Information
    Serial Number: 8ABC123
    Asset Tag: Not Specified
EOF
  cat >"$run/environment/lshw.json" <<'EOF'
$ lshw -json -quiet
{
  "id" : "broadwell",
  "class" : "system",
  "serial" : "8ABC123",
  "uuid" : "4C4C4544-0042-5A10-8038-B1C04F4D3532",
  "children" : [ {
      "class" : "network",
      "serial" : "20:47:47:aa:e3:99"
    }, {
      "class" : "disk",
      "serial" : "S21JNXABCD1234A"
    } ]
}
[exit 0]
EOF
  list_sums "$run"
  cat >"$run/README.md" <<'EOF'
# A run

Both ran on the same disk (serial `S21JNXABCD1234A`). What differs is the kernel.
EOF
}

# A run from a board without a DMI table: dmidecode gives up no value, lshw
# knows the board's serial number, /proc/cpuinfo prints it after the
# processors, and the card's serial sits where lsblk and the README have it.
make_board() {
  local run="$1"
  make_run "$run"
  cat >"$run/environment/dmidecode.txt" <<'EOF'
$ dmidecode
# dmidecode 3.7
Reading SMBIOS/DMI data from sysfs.
dmidecode: /sys/firmware/dmi/tables/smbios_entry_point: No such file or directory
[exit 1]
EOF
  cat >"$run/environment/cpuinfo.txt" <<'EOF'
$ cat /proc/cpuinfo
processor	: 0
BogoMIPS	: 38.40
Features	: fp asimd evtstrm crc32 aes pmu sha1 sha2 crc32
CPU implementer	: 0x41
CPU architecture: 8
CPU variant	: 0x0
CPU part	: 0xd03
CPU revision	: 4

Serial		: 00000000a1b2c3d4
Model		: Raspberry Pi 3 Model B Rev 1.2
Revision	: a01082
[exit 0]
EOF
  sed -i 's/"serial" : "8ABC123"/"serial" : "00000000a1b2c3d4"/' "$run/environment/lshw.json"
  sed -i 's/S21JNXABCD1234A/0x1a2b3c4d/' "$run/environment/lsblk.txt" "$run/README.md"
}

echo "--- a run directory"
run="$tmp/run"
make_run "$run"
out="$tmp/out"
# What a redaction never does: lose a line.
files=(environment/dmidecode.txt environment/lsblk.txt environment/lshw.json README.md)
lines_before=()
for file in "${files[@]}"; do lines_before+=("$(wc -l <"$run/$file")"); done
partition_row_before="$(grep -a -v '^[ -~]' "$run/environment/lsblk.txt")"
redact 0 "$run"
check "the first pass exits 0" [ "$rc" -eq 0 ]
for i in "${!files[@]}"; do
  check "${files[$i]} keeps every line" [ "$(wc -l <"$run/${files[$i]}")" = "${lines_before[$i]}" ]
done
check "the first pass names the four files" grep -qe 'took the identifiers out of 4 file(s): environment/dmidecode.txt environment/lsblk.txt environment/lshw.json README.md' "$out"
for value in 8ABC123 S21JNXABCD1234A A200447030F43524 4C4C4544-0042-5A10-8038-B1C04F4D3532 0x03AB0001; do
  check "no file of the run holds $value any more" lacks "$value" "$run"
done
check "a memory serial of one repeated character stays" holds 'Serial Number: 0000' "$run/environment/dmidecode.txt"
check "a placeholder asset tag stays" holds 'Asset Tag: To Be Filled By O.E.M' "$run/environment/dmidecode.txt"
check "Not Specified stays" holds 'Asset Tag: Not Specified' "$run/environment/dmidecode.txt"
check "the product name stays" holds 'Product Name: Latitude E5450' "$run/environment/dmidecode.txt"
check "a part number stays" holds 'Part Number: HMA41GS6AFR8N-TD' "$run/environment/dmidecode.txt"
check "an OEM string loses its value" holds "String 1: $mark" "$run/environment/dmidecode.txt"
check "the disk model stays in lsblk" grep -Eqe 'Samsung SSD 850 EVO 500GB +<redacted>' "$run/environment/lsblk.txt"
check "a MAC address, a port, stays in lshw" holds '"serial" : "20:47:47:aa:e3:99"' "$run/environment/lshw.json"
check "the UUID is a string still" holds "\"uuid\" : \"$mark\"" "$run/environment/lshw.json"
check "the README keeps its sentence" holds "disk (serial \`$mark\`)" "$run/README.md"
check "the checksum list passes on the copy" sums_pass "$run"
check "the README, written after the list, has no line in it" [ "$(awk '$2 == "./README.md"' "$run/SHA256SUMS" | wc -l)" -eq 0 ]
check "lshw's JSON still parses" lshw_json_parses "$run/environment/lshw.json"
check "lsblk's ROTA column still lines up" rota_lines_up "$run/environment/lsblk.txt"
check "the partition's row is as it was" [ "$partition_row_before" = "$(grep -a -v '^[ -~]' "$run/environment/lsblk.txt")" ]

echo "--- a second pass"
before="$(digest "$run")"
redact 0 "$run"
check "the second pass exits 0" [ "$rc" -eq 0 ]
check "the second pass says there is nothing to do" grep -qe 'nothing to redact' "$out"
check "the second pass changes no byte" [ "$before" = "$(digest "$run")" ]
check "the checksum list still passes" sums_pass "$run"

echo "--- a value the script does not know a file for"
other="$tmp/other"
make_run "$other"
echo "disk serial S21JNXABCD1234A" >"$other/summary.txt"
list_sums "$other"
before="$(digest "$other")"
redact 1 "$other"
check "the pass fails" [ "$rc" -ne 0 ]
check "the refusal names the file" grep -qe 'summary.txt still holds a value this script takes out elsewhere' "$out"
check "the refusal names the search" grep -qeF "grep -nF 'S21JNXABCD1234A'" "$out"
check "the refusal says nothing was changed" grep -qe 'Nothing was changed' "$out"
check "the directory is as it was" [ "$before" = "$(digest "$other")" ]
check "the checksum list passes there" sums_pass "$other"

echo "--- a file the checksum list names twice"
twice="$tmp/twice"
make_run "$twice"
line="$(awk '$2 == "./environment/dmidecode.txt"' "$twice/SHA256SUMS")"
printf '%s\n' "$line" >>"$twice/SHA256SUMS"
before="$(digest "$twice")"
redact 1 "$twice"
check "the pass fails" [ "$rc" -ne 0 ]
check "the refusal names the file and the rule" grep -qe 'SHA256SUMS of .* names environment/dmidecode.txt more than once; nothing was changed' "$out"
check "the directory is as it was" [ "$before" = "$(digest "$twice")" ]

echo "--- a README that names a unit in a form the script does not replace"
prose="$tmp/prose"
make_run "$prose"
printf '\nThe service tag 8ABC123 is on the bottom cover.\n' >>"$prose/README.md"
before="$(digest "$prose")"
redact 1 "$prose"
check "the pass fails" [ "$rc" -ne 0 ]
check "the refusal names the README and the form" grep -qe 'README.md would still hold a value this script takes out elsewhere, in a form this script does not replace' "$out"
check "the refusal names the search" grep -qeF "grep -nF '8ABC123' README.md" "$out"
check "the directory is as it was" [ "$before" = "$(digest "$prose")" ]

echo "--- an OEM string that sits in another file too"
oem="$tmp/oem"
make_run "$oem"
sed -i 's/8ABC123\[4\]/5F[88]A1/' "$oem/environment/dmidecode.txt"
echo "board 5F[88]A1" >"$oem/notes.txt"
list_sums "$oem"
before="$(digest "$oem")"
redact 1 "$oem"
check "the pass fails" [ "$rc" -ne 0 ]
check "the refusal names the file" grep -qe 'notes.txt still holds a value this script takes out elsewhere' "$out"
check "the refusal names the search" grep -qeF "grep -nF '5F[88]A1' notes.txt" "$out"
check "the directory is as it was" [ "$before" = "$(digest "$oem")" ]

echo "--- a SERIAL column too narrow for the mark"
narrow="$tmp/narrow"
make_run "$narrow"
{
  echo '$ lsblk -o NAME,SIZE,TYPE,SERIAL,ROTA,TRAN'
  nrow() { printf '%-10s%7s %-5s %-8s %-5s %s\n' "$@"; }
  nrow NAME SIZE TYPE SERIAL ROTA TRAN
  nrow sda 465.8G disk QM00001 0 sata
  echo '[exit 0]'
} >"$narrow/environment/lsblk.txt"
list_sums "$narrow"
narrow_lines="$(wc -l <"$narrow/environment/lsblk.txt")"
redact 0 "$narrow"
check "the pass exits 0" [ "$rc" -eq 0 ]
check "the short serial is gone" lacks QM00001 "$narrow"
check "the column gets the mark's head and keeps its width and its separating space" grep -aEe '^sda +465\.8G +disk +<redact> +0 +sata$' "$narrow/environment/lsblk.txt"
check "no line is lost" [ "$narrow_lines" = "$(wc -l <"$narrow/environment/lsblk.txt")" ]
check "the checksum list passes" sums_pass "$narrow"
before="$(digest "$narrow")"
redact 0 "$narrow"
check "a second pass changes no byte" [ "$before" = "$(digest "$narrow")" ]

echo "--- CRLF files"
crlf="$tmp/crlf"
make_run "$crlf"
for file in "${files[@]}"; do sed -i 's/$/\r/' "$crlf/$file"; done
redact 0 "$crlf"
check "the pass exits 0" [ "$rc" -eq 0 ]
for file in "${files[@]}"; do
  check "$file keeps a CR on every line" [ "$(grep -ac $'\r$' "$crlf/$file")" -eq "$(wc -l <"$crlf/$file")" ]
done
check "the serials are gone" lacks 8ABC123 "$crlf"
check "the checksum list passes" sums_pass "$crlf"
before="$(digest "$crlf")"
redact 0 "$crlf"
check "a second pass changes no byte" [ "$before" = "$(digest "$crlf")" ]
crlf_value="$tmp/crlf-value"
make_run "$crlf_value"
sed -i 's/$/\r/' "$crlf_value/environment/dmidecode.txt"
printf '    Serial Number: CRLF12345\r\n' >>"$crlf_value/environment/dmidecode.txt"
echo "unit CRLF12345" >"$crlf_value/notes.txt"
list_sums "$crlf_value"
before="$(digest "$crlf_value")"
redact 1 "$crlf_value"
check "a value taken out of a CRLF file is found in another file" grep -qe "notes.txt still holds a value this script takes out elsewhere" "$out"
check "the directory is as it was" [ "$before" = "$(digest "$crlf_value")" ]

echo "--- a board without a DMI table: cpuinfo prints its serial number"
board="$tmp/board"
make_board "$board"
board_lines="$(wc -l <"$board/environment/cpuinfo.txt")"
list_sums "$board"
redact 0 "$board"
check "the pass exits 0" [ "$rc" -eq 0 ]
check "it names cpuinfo.txt among the files" grep -qe 'environment/cpuinfo.txt' "$out"
check "the Serial line keeps its key and gets the mark" grep -ae "^Serial$(printf '\t\t'): $mark" "$board/environment/cpuinfo.txt"
check "the board's serial number is in no file any more" lacks 00000000a1b2c3d4 "$board"
check "the card's serial is in no file any more" lacks 0x1a2b3c4d "$board"
check "the board's model and revision stay" holds 'Raspberry Pi 3 Model B Rev 1.2' "$board/environment/cpuinfo.txt"
check "the revision stays" holds 'Revision	: a01082' "$board/environment/cpuinfo.txt"
check "the CPU part stays" holds 'CPU part	: 0xd03' "$board/environment/cpuinfo.txt"
check "cpuinfo keeps every line" [ "$board_lines" = "$(wc -l <"$board/environment/cpuinfo.txt")" ]
check "the checksum list passes" sums_pass "$board"
before="$(digest "$board")"
redact 0 "$board"
check "a second pass changes no byte" [ "$before" = "$(digest "$board")" ]

echo "--- that serial number in a file the script does not know"
board_other="$tmp/board-other"
make_board "$board_other"
echo "board 00000000a1b2c3d4" >"$board_other/notes.txt"
list_sums "$board_other"
before="$(digest "$board_other")"
redact 1 "$board_other"
check "the pass fails" [ "$rc" -ne 0 ]
check "the refusal names the file" grep -qe 'notes.txt still holds a value this script takes out elsewhere' "$out"
check "the directory is as it was" [ "$before" = "$(digest "$board_other")" ]

echo "--- that serial number in a CRLF file"
board_crlf="$tmp/board-crlf"
make_board "$board_crlf"
sed -i 's/$/\r/' "$board_crlf/environment/cpuinfo.txt"
list_sums "$board_crlf"
redact 0 "$board_crlf"
check "the pass exits 0" [ "$rc" -eq 0 ]
check "cpuinfo keeps a CR on every line" [ "$(grep -ac $'\r$' "$board_crlf/environment/cpuinfo.txt")" -eq "$(wc -l <"$board_crlf/environment/cpuinfo.txt")" ]
check "the serial is gone" lacks 00000000a1b2c3d4 "$board_crlf"
check "the checksum list passes" sums_pass "$board_crlf"
before="$(digest "$board_crlf")"
redact 0 "$board_crlf"
check "a second pass changes no byte" [ "$before" = "$(digest "$board_crlf")" ]

echo "--- what is refused"
redact 1 /mnt/pool/archive/cpu-benchmarks/finn-2019-laptop/20261212T025221Z-nixos
check "a directory under /mnt is refused" [ "$rc" -ne 0 ]
check "the refusal names the archive rule" grep -qe 'under /mnt: an archive keeps a run as it was recorded' "$out"
mkdir -p "$tmp/not-a-run"
redact 1 "$tmp/not-a-run"
check "a directory without the three files is refused" [ "$rc" -ne 0 ]
check "the refusal names the three files" grep -qe 'README.md, manifest.tsv and SHA256SUMS' "$out"
redact 2
check "no argument is the usage" [ "$rc" -eq 2 ]
check "the usage names the script" grep -qe 'usage: bench/redact-run.sh <run directory>' "$out"

echo "--- $passes passed, $failures failed"
[ "$failures" -eq 0 ]
