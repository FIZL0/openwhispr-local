# A --then file for tools/device-test.sh: series.sh, then what VoiceOver is given during a dictation, a start and a
# discard with Reduce Motion, and the keyboard without Full Access (the widest button and a three-line message).
. "$root/journal/2026-12-28-F26a-steady-layout/series.sh"

say "what VoiceOver is given while it listens"
tap dictate3 "$x"; sleep 2
ui source >"$out/listening.xml"
tap discard3 $side; sleep 1
ui source >"$out/ready.xml"

motion() {  # on|off
  wda launch com.apple.Preferences; sleep 2  # no link goes there on iOS 27
  wda tap "name == 'BackButton'" 1 2>/dev/null || true
  wda tap "label == 'Accessibility'" 10; sleep 2
  wda tap "label == 'Motion'" 10; sleep 1
  wda "$1" "type == 'XCUIElementTypeSwitch' AND label == 'Reduce Motion'"; sleep 1
  shot "motion-$1"
}
say "with Reduce Motion"
motion on
field; use_keyboard; sleep 1
ios15 forward 9100 9100 >"$out/forward2.log" 2>&1 & forward=$!
sleep 2
python3 -I "$here/record.py" stream "$out/frames" 60 >"$out/record2.log" 2>&1 & recorder=$!
sleep 2
tap still "$x"; sleep 3
tap stilldiscard $side; sleep 2
kill $recorder $forward 2>/dev/null || true
wait $recorder $forward 2>/dev/null || true
motion off

say "without Full Access"
wda stop com.apple.Preferences; ui open "App-prefs:$app"; sleep 2; wda tap "name == 'KEYBOARDS'"
wda off "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"; sleep 1
wda stop com.apple.Preferences
field; use_keyboard 'Open Settings'; sleep 1; shot needs-full-access
