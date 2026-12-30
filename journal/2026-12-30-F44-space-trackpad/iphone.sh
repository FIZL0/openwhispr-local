# tools/device-test.sh --then THIS: the space bar as a trackpad on the dictation keyboard, the full keyboard and Apple's,
# in Notes and Messages (F44). Each case writes the same three lines, holds or taps space, slides, and types a mark: where
# the mark lands is where the cursor was. The keyboard's log has the haptics of each case. Nothing is sent, and the note
# and the draft are deleted.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
. "$root/journal/2026-12-29-F36-full-keyboard/keys.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
text=${TEXT:-$'one two three\nfour five six\nseven eight nine'}
apps=${APPS:-notes messages} keyboards=${KEYBOARDS:-dictation full apple}
results=$out/results.txt

wda_id() {  # wda_id METHOD PATH BODY: WebDriverAgent itself, in its session
  local sid; sid=$(curl -s -m 20 http://127.0.0.1:8100/status | python3 -Ic 'import json, sys; print(json.load(sys.stdin)["sessionId"])')
  curl -s -m 60 -X "$1" -H 'Content-Type: application/json' ${3:+-d "$3"} "http://127.0.0.1:8100/session/$sid$2"
}
element() { wda_id POST /element "{\"using\": \"predicate string\", \"value\": \"$field\"}" | python3 -Ic 'import json, sys; print(json.load(sys.stdin)["value"]["ELEMENT"])'; }
write() {  # the field with the three lines, the cursor at their end
  local e; e=$(element)
  wda_id POST "/element/$e/clear" '{}' >/dev/null
  wda_id POST "/element/$e/value" "$(python3 -Ic 'import json, sys; print(json.dumps({"value": [sys.argv[1]]}))' "$1")" >/dev/null
  sleep 0.6
}
# Where the keys are, in pixels: found once for each keyboard. A look by name takes seconds.
keys_at() {
  case $keyboard in
    dictation) mark_at=$(pixels $(wda keyat Comma)); delete_at=$(pixels $(wda keyat Delete)) ;;
    full) mark_at=$(key_at x); delete_at='1112 2109' ;;
    apple) mark_at=$(pixels $(wda where "type == 'XCUIElementTypeKey' AND name ==[c] 'x'")); delete_at=$(pixels $(wda where "name ==[c] 'delete'")) ;;
  esac
}
pixels() { echo $((${1%.*} * 3)) $((${2%.*} * 3)); }
mark() { ui tap $mark_at >/dev/null; sleep 0.5; }
erase() { ui tap $delete_at >/dev/null; sleep 0.4; }
# The cursor to the end with a tap in the field, as a person does it. Text that a test writes from outside is no way to
# start: iOS does not tell the keyboard, which then sees the text of before.
to_end() { ui tap $end_at >/dev/null; sleep 0.7; }
haptics() { { grep -aoE 'trackpad haptic: [a-zA-Z, ]+' "$out/syslog.log" || true; } | sed 's/trackpad haptic: //'; }
landed() {  # where the mark is: line and column, from 0
  python3 -Ic '
import sys
want, got = sys.argv[1], sys.argv[2]
i = next((i for i, c in enumerate(got) if i >= len(want) or c != want[i]), None)
if i is None: print("nothing typed"); sys.exit()
line = got[:i].count("\n"); col = i - (got[:i].rfind("\n") + 1)
print(f"{line}:{col}", repr(got[i:i + 2]), "" if got[:i] + got[i + 1:] == want else "TEXT CHANGED " + repr(got))' "$text" "$1"
}
again() {  # the text written anew
  write "$text"; to_end; mark; erase
}
try() {  # try NAME GESTURE: 'tap', 'slip DX', or 'held SPEED DX,DY …' (each from the start)
  local name=$1 before after got; shift
  to_end; before=$(haptics | wc -l)
  case $1 in
    tap) wda path "$sx,$sy" "$sx,$sy" ;;
    slip) wda path "$sx,$sy" "$((sx + $2)),$sy" ;;
    held|slide)
      local how=$1 speed=$2 points=("$sx,$sy") p; shift 2
      for p in "$@"; do points+=("$((sx + ${p%,*})),$((sy + ${p#*,}))"); done
      if [ "$how" = slide ]; then wda path "${points[@]}"; else wda held "$speed" "${points[@]}"; fi ;;
  esac
  sleep 0.5; mark
  got=$(wda text "$field"); after=$(haptics | tail -n +$((before + 1)) | tr '\n' ' ')
  printf '%-9s %-9s %-22s %-32s %s\n' "$app_name" "$keyboard" "$name" "$(landed "$got")" "$after" | tee -a "$results"
  erase; case $(landed "$got") in *CHANGED*) erase ;; esac  # the space that was typed
  got=$(wda text "$field")
  [ "$got" = "$text" ] || { say "the text was '$got': written anew"; again; }
}
cases() {
  try tap tap
  try 'slip -30' slip -30
  try 'hold only' held 100 0,0
  try 'slide, no hold' slide 900 -60,0
  try 'left 60 slowly' held 40 -60,0
  try 'left 60 fast' held 1200 -60,0
  try 'left 60, right 40' held 40 -60,0 -20,0
  try 'up 22' held 60 0,-22
  try 'up 44' held 60 0,-44
  try 'up 44, down 22' held 60 0,-44 0,-22
  try 'left 60, up 30' held 60 -60,0 -60,-30
  try 'past the end' held 100 60,0
  try 'up past the start' held 200 0,-150
  try 'to the very start' held 200 0,-100 -150,-100
}
blanks() {  # with TEXT=$'one two\n\nthree four\n\n\nfive six'
  local d
  for d in 22 44 66 88 110 132; do try "up $d" held 60 0,-$d; done
  try 'up 200, down 44' held 100 0,-200 0,-156
  try 'up 200, down 110' held 100 0,-200 0,-90
  # From the first line down, through lines the keyboard has not seen (Notes only).
  for d in 44 66; do end_at='900 393' try "from the top, down $d" held 60 0,$d; done
}
measures() {  # how far the cursor goes for how far the finger does
  local d
  for d in 10 16 22 28 34 40 46 52 58 64 76; do try "up $d" held 60 0,-$d; done
  for d in 10 20 30 40 50 60 80; do try "left $d" held 40 -$d,0; done
  for d in 40 60 80; do try "left $d at 400" held 400 -$d,0; try "left $d at 1000" held 1000 -$d,0; done
}
space_at() {
  case $keyboard in
    dictation) read -r sx sy < <(wda keyat Space) ;;
    full) sx=196 sy=756 ;;
    apple) read -r sx sy < <(wda where "name == 'space'") ;;
  esac
  sx=${sx%.*} sy=${sy%.*}
}
switch() {
  curl -s -m 20 http://127.0.0.1:8100/status >/dev/null || { say "WebDriverAgent is gone: starting it again"; sleep 5; ui up; }
  case $keyboard in
    dictation) use_keyboard ;;
    full) pick_keyboard 'OpenWhispr Local'; wda wait "name == 'fullKeyboardDictate'" 8 ;;
    apple) pick_keyboard English ;;
  esac
  sleep 1
}
full_keyboard() {  # full_keyboard on|off
  open_app; wda tap "name == 'openSettings'"; sleep 1
  wda "$1" "type == 'XCUIElementTypeSwitch' AND name == 'usesFullKeyboard'"; sleep 1
  wda stop "$app"; sleep 2; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true
}

wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
for keyboard in $keyboards; do
  case $keyboard in dictation) full_keyboard off ;; full) full_keyboard on ;; esac
  for app_name in $apps; do
    say "$keyboard in $app_name"
    if [ $app_name = notes ]; then
      field="type == 'XCUIElementTypeTextView'"
      notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus
      end_at='900 900'
    else
      field="name == 'messageBodyField'"
      ui open "sms:+15555550100"; sleep 3; wda tap "$field" 10; sleep 1
    fi
    switch; space_at; keys_at; say "space at $sx,$sy"
    write "$text"
    if [ $app_name = messages ]; then  # the right end of the field's last line
      end_at=$(python3 -Ic 'import json, sys; r = json.load(sys.stdin)["value"]; print(round((r["x"] + r["width"] - 12) * 3), round((r["y"] + r["height"] - 14) * 3))' < <(wda_id GET "/element/$(element)/rect"))
    fi
    again
    ${CASES:-cases}
    # The keys while the finger is still down.
    to_end; (wda held 10 "$sx,$sy" "$((sx - 30)),$sy") & sleep 2.2; shot "held-$keyboard-$app_name"; wait $!
    write ''
    if [ $app_name = notes ]; then wda tap "label == 'Done'" 2 2>/dev/null || true
    else tap_if Cancel; tap_if 'Delete Draft'; fi
  done
done
if [ -z "${SILENT:-}" ]; then kill $syslog 2>/dev/null || true; wait $syslog 2>/dev/null || true; return 0; fi

say "without Full Access nothing ticks"
full_access() {
  local try
  for try in 1 2 3 4; do
    wda stop com.apple.Preferences; ui open "App-prefs:$app"
    if wda tap "name == 'KEYBOARDS'" 6 2>/dev/null; then break; fi
  done
  wda "$1" "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"
  wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
  wda stop com.apple.Preferences
}
app_name=notes field="type == 'XCUIElementTypeTextView'" end_at="900 900"
for keyboard in dictation full; do
  case $keyboard in dictation) full_keyboard off ;; full) full_keyboard on ;; esac
  full_access off
  notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus
  pick_keyboard "OpenWhispr Local"; sleep 2
  # By place: WebDriverAgent does not always see into the keyboard.
  case $keyboard in
    dictation) sx=250 sy=750 mark_at="75 2250" delete_at="924 2250" ;;
    full) space_at; keys_at ;;
  esac
  again; for n in 1 2 3; do try "no Full Access $n" held 40 -60,0; done; shot "no-full-access-$keyboard"
  write ""; wda tap "label == 'Done'" 2 2>/dev/null || true
  full_access on
done
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
