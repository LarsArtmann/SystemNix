# shellcheck shell=bash
# desk-activity: writes when the last input at the desk came.
#
#   desk-activity <state file> <heartbeat seconds>
#
# One source: the seat. Every key, pointer move, scroll, gesture and touch
# that the compositor's library sees (libinput debug-events) is input. A
# device that is added or removed is not input, and no key code is ever
# shown. The stream needs the seat: the unit runs in the input group and
# starts after udev has announced the devices.
#
# What it does not see: work from another device over SSH. Bytes a client
# sends are no hand on a keyboard here: on this host every command of an
# agent session is an SSH session with a terminal, and a full-screen program
# left open in one answers that terminal's queries at about 140 bytes a
# second (read on 2026-12-21, at night, with nobody at the desk). A witness
# that counted them read the desk busy at every poll.
#
# The state file is one JSON object, replaced by a rename:
#   seen_at      when this witness last looked: its heartbeat
#   last_input   when the last input came, 0 when none came since the start
#   burst_since  when the current run of input began (after five quiet
#                minutes a new run begins), 0 like above
#
# The file is rewritten the second input arrives and every heartbeat seconds
# while nothing happens, so a reader can tell a quiet desk from a dead
# witness. A start is not input: the file says "nothing seen" until something
# is, so a restart of this unit in the night never looks like somebody at the
# desk. An event stream that ends ends the witness, and its unit starts it
# again.

file=$1
heartbeat=$2

now=${EPOCHSECONDS:?}
last_input=0
burst_since=0
held_input=-1
held_at=0

publish() {
  printf '{"seen_at":%s,"last_input":%s,"burst_since":%s}\n' "$now" "$last_input" "$burst_since" > "$file.tmp"
  mv -f "$file.tmp" "$file"
  held_input=$last_input
  held_at=$now
}

input() {
  if (( last_input == 0 || now - last_input > 300 )); then
    burst_since=$now
  fi
  last_input=$now
}

publish
while :; do
  now=${EPOCHSECONDS:?}
  if (( (last_input != held_input && now > held_at) || now - held_at >= heartbeat )); then
    publish
  fi
  rc=0
  IFS= read -r -t 1 line || rc=$?
  now=${EPOCHSECONDS:?}
  if (( rc == 0 )); then
    if [[ $line =~ (^|[[:space:]])(POINTER_[A-Z_]+|KEYBOARD_KEY|SCROLL_[A-Z_]+|GESTURE_[A-Z_]+|TOUCH_[A-Z_]+|TABLET_[A-Z_]+|SWITCH_TOGGLE) ]]; then
      input
    fi
  elif (( rc > 128 )); then
    # No event this second.
    :
  else
    # The event stream ended.
    exit 1
  fi
done < <(stdbuf -oL libinput debug-events)
