# tools/device-test.sh --then THIS: with iOS's own switch for the key click off, the full keyboard's keys ask for none,
# and with it on they do (F36d). The switch ends as it was.
. "$root/journal/2026-12-28-F38-keyboard-records/helpers.sh"
. "$root/journal/2026-12-29-F36-full-keyboard/keys.sh"
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
switch="type == 'XCUIElementTypeSwitch' AND (name == 'Sound' OR label == 'Sound')"
row() {  # row LABEL: scrolls Settings down to this row and opens it
  local i
  for i in 1 2 3 4 5 6; do
    if wda wait "label == '$1' AND visible == 1" 2 2>/dev/null; then sleep 1; wda tap "label == '$1' AND visible == 1"; sleep 2; return; fi
    ui swipe 590 1700 590 1000 >/dev/null; sleep 1
  done
  fail "Settings has no '$1'"
}
page() { wda launch com.apple.Preferences; sleep 2; row 'Sounds & Haptics'; row 'Keyboard Feedback'; }
clicks() {  # clicks NAME: types, and sets n to the clicks the keyboard asked for
  notes; focus; wda wait "name == 'fullKeyboardDictate'" 8 || pick_keyboard 'OpenWhispr Local'
  wda wait "name == 'fullKeyboardDictate'" 8 || fail "the full keyboard is not there"
  still_ours
  pymobiledevice3 syslog live --udid "$udid" -pn OpenWhisprLocalKeyboard --label --out "$out/$1.log" >/dev/null 2>&1 &
  local pid=$!; sleep 3; type_keys ' hello '; sleep 2; kill $pid 2>/dev/null || true; wait $pid 2>/dev/null || true
  n=$({ grep -a 'systemSoundID = 1104' "$out/$1.log" || true; } | wc -l); say "$1: $n clicks for 7 keys"
}
wda launch "$app"; wda tap "name == 'setupLater'" 5 2>/dev/null || true
open_app; wda tap "name == 'openSettings'"; sleep 1
wda on "type == 'XCUIElementTypeSwitch' AND name == 'usesFullKeyboard'"; sleep 1
wda stop $app; sleep 7; ios15 kill "$app.keyboard" >/dev/null 2>&1 || true
notes; wda tap "label == 'New note'" 3 2>/dev/null || true; sleep 2; focus; pick_keyboard 'OpenWhispr Local'
page; shot 10-sound; was=$(wda text "$switch"); say "Sound was: $was"
put_back() { page; if [ "$was" = 1 ]; then wda on "$switch"; else wda off "$switch"; fi; say "Sound is again: $(wda text "$switch")"; }
wda on "$switch"; (clicks on; echo "$n" >"$out/on.n") || { put_back; fail "typing with Sound on"; }
page; wda off "$switch"; (clicks off; echo "$n" >"$out/off.n") || { put_back; fail "typing with Sound off"; }
put_back
[ "$(cat "$out/on.n")" = 7 ] && [ "$(cat "$out/off.n")" = 0 ] || fail "clicks with Sound on: $(cat "$out/on.n"), off: $(cat "$out/off.n")"
