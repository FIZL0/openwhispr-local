# tools/device-test.sh --then THIS: the space bar as a trackpad on the dictation keyboard, the full keyboard and Apple's,
# in Notes and Messages (F44). Each case writes the same three lines, holds or taps space, slides, and types a mark: where
# the mark lands is where the cursor was. The keyboard's log has the haptics of each case. Nothing is sent, and the note
# and the draft are deleted.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
. "$root/journal/2026-12-29-F36-full-keyboard/keys.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
text=$'one two three\nfour five six\nseven eight nine'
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
mark() {
  case $keyboard in
    dictation) wda key Comma ;;
    full) type_keys x ;;
    apple) wda tap "type == 'XCUIElementTypeKey' AND name ==[c] 'x'" ;;
  esac
  sleep 0.5
}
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
try() {  # try NAME GESTURE: 'tap', 'slip DX', or 'held SPEED DX,DY …' (each from the start)
  local name=$1 before after got; shift
  write "$text"; before=$(haptics | wc -l)
  case $1 in
    tap) wda path "$sx,$sy" "$sx,$sy" ;;
    slip) wda path "$sx,$sy" "$((sx + $2)),$sy" ;;
    held)
      local speed=$2 points=("$sx,$sy") p; shift 2
      for p in "$@"; do points+=("$((sx + ${p%,*})),$((sy + ${p#*,}))"); done
      wda held "$speed" "${points[@]}" ;;
  esac
  sleep 0.5; mark
  got=$(wda text "$field"); after=$(haptics | tail -n +$((before + 1)) | tr '\n' ' ')
  printf '%-9s %-9s %-22s %-32s %s\n' "$app_name" "$keyboard" "$name" "$(landed "$got")" "$after" | tee -a "$results"
}
cases() {
  try tap tap
  try 'slip -30' slip -30
  try 'hold only' held 100 0,0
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
space_at() {
  case $keyboard in
    dictation) read -r sx sy < <(wda keyat Space) ;;
    full) sx=196 sy=756 ;;
    apple) read -r sx sy < <(wda where "name == 'space'") ;;
  esac
  sx=${sx%.*} sy=${sy%.*}
}
switch() {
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
    else
      field="name == 'messageBodyField'"
      ui open "sms:+15555550100"; sleep 3; wda tap "$field" 10; sleep 1
    fi
    switch; space_at; say "space at $sx,$sy"
    cases
    # The keys while the finger is still down.
    write "$text"; (wda held 10 "$sx,$sy" "$((sx - 30)),$sy") & sleep 2.2; shot "held-$keyboard-$app_name"; wait $!
    write ''
    if [ $app_name = notes ]; then wda tap "label == 'Done'" 2 2>/dev/null || true
    else tap_if Cancel; tap_if 'Delete Draft'; fi
  done
done
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
