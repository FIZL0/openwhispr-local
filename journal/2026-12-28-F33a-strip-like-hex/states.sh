# A --then file for tools/device-test.sh: every state of the dictation keyboard's strip, dark and light, on the test
# iPhone: an error (no speech model yet), rest, a pressed mark, listening, processing (Polished, so with the clean-up
# model), inserted; a dark keyboard over a light app; the changes recorded, also with Reduce Motion; and no Full Access.
# It downloads two models, and leaves the iPhone dark, as it was.
#   tools/device-test.sh --wav LONG.wav --then THIS     (LONG.wav: filler.wav of F15a 13 times, each with 0.6 s quiet)
f26a=$root/journal/2026-12-28-F26a-steady-layout
field() { wda tap "name == 'tryField'"; use_keyboard; sleep 1; }
session() {
  open_app -testInput "$input"; sleep 1
  wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; sleep 3
  wda tap "name == 'BackButton'"; sleep 1
}
at() { wda keyat "$1" >"$out/at.txt"; read -r x y <"$out/at.txt"; X=$(python3 -c "print(round($x * 3))") Y=$(python3 -c "print(round($y * 3))"); }
download() {  # NAME ID
  if ! wda wait "label == 'Download $1'" 4 2>/dev/null; then return; fi
  wda tap "label == 'Download $1'"
  wda wait "name == 'status $2' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200
}
motion() {  # on|off
  wda launch com.apple.Preferences; sleep 2  # no link goes there on iOS 27
  wda tap "name == 'BackButton'" 1 2>/dev/null || true
  wda tap "label == 'Accessibility'" 10; sleep 2
  wda tap "label == 'Motion'" 10; sleep 1
  wda "$1" "type == 'XCUIElementTypeSwitch' AND label == 'Reduce Motion'"; sleep 1
}
film() { python3 -I "$f26a/record.py" stream "$out/$1" "$2" >"$out/$1.log" 2>&1 & recorder=$!; sleep 2; }
press() {
  wda keyat 'Question mark' >"$out/at.txt"; read -r x y <"$out/at.txt"
  python3 -I "$root/journal/2026-12-28-F26c-system-look/press.py" "$x" "$y" "$out/$1.png" 250 >/dev/null || true
}
wda look dark
session; field; wda key Dictate; sleep 1; shot error-1
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
download 'Ribbon 1' ribbon-1
download 'Text Edit 0.8B' openwhispr-text-edit-0.8b-v1-q8_0
ios15 forward 9100 9100 >"$out/forward.log" 2>&1 & forward=$!
sleep 2
wda look dark
for look in dark light; do
  say "$look"
  wda look $look; sleep 1
  session; field; wda key Polished; sleep 1  # opened again: an open keyboard does not follow the change (B4)
  shot $look-rest
  press $look-question
  wda key Delete; sleep 1
  if [ $look = dark ]; then film frames 60; fi
  wda key Dictate; sleep 28; shot $look-listening
  at Done; ui tap $X $Y
  for n in 1 2 3 4 5 6 7 8; do shot $look-$n; done
  sleep 8
done
session; field; wda key Raw; sleep 1
wda key Dictate; sleep 4; wda key Done; sleep 2; shot light-after-5
wda look dark; sleep 1
session; field; wda key Raw; sleep 1
wda key Dictate; sleep 4; wda key Done; sleep 2; shot dark-after-5
wda key Polished; sleep 1; wda key Dictate; sleep 105  # long enough for "Taking longer than usual…"
at Done; ui tap $X $Y; sleep 2.5
for n in 1 2 3 4 5 6; do shot dark-slow-$n; done
wda look light; sleep 1
open_app -testDarkKeyboard; wda tap "name == 'darkField'"; use_keyboard; sleep 1; shot dark-in-light-rest; press dark-in-light-question
wda look dark
say "with Reduce Motion"
motion on
session; field; wda key Raw
at Dictate; main="$X $Y"
film frames-still 25
ui tap $main; sleep 3
wda key Discard; sleep 1
wait $recorder || true
motion off
kill $forward 2>/dev/null || true
say "without Full Access"
wda stop com.apple.Preferences; ui open "App-prefs:$app"; sleep 2; wda tap "name == 'KEYBOARDS'"
wda off "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"; sleep 1
wda stop com.apple.Preferences
open_app; wda tap "name == 'tryField'"; use_keyboard 'Open Settings'; sleep 1; shot full-access
