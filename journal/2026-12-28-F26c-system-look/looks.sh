# A --then file for tools/device-test.sh: Apple's keyboard and the dictation keyboard in the test app's field, light and
# dark, at rest and with a key pressed; the language list; a dictation; and a field that asks for a dark keyboard while
# the iPhone is light. It downloads Ribbon 1 when it is not there, and leaves the iPhone dark, as it was.
#   tools/device-test.sh --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav --then THIS
here=$root/journal/2026-12-28-F26c-system-look
download() {  # NAME ID
  if ! wda wait "label == 'Download $1'" 4 2>/dev/null; then return; fi
  wda tap "label == 'Download $1'"
  wda wait "name == 'status $2' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200
}
press() {  # where|keyat WHAT OUT: a picture with the key pressed
  wda "$1" "$2" >"$out/at.txt"
  read -r x y <"$out/at.txt"
  python3 -I "$here/press.py" "$x" "$y" "$out/$3.png" 250 >/dev/null
  say "pressed $2: $out/$3.png"
}
field() { wda tap "name == 'tryField'"; use_keyboard; sleep 1; }

open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
download 'Ribbon 1' ribbon-1
ios15 forward 9100 9100 >"$out/forward.log" 2>&1 & forward=$!
for look in light dark; do
  say "$look"
  wda look $look
  open_app; field
  shot ours-$look
  press keyat 'Question mark' ours-$look-question
  press keyat Space ours-$look-space
  press keyat Delete ours-$look-delete
  wda key Language; sleep 1; shot ours-$look-languages
  wda key Close; sleep 1
  pick_keyboard English; sleep 2
  shot apple-$look
  wda tap "name == 'more'"; sleep 1
  press where "name == '?'" apple-$look-question
  press where "name == 'space'" apple-$look-space
  wda tap "name == 'more'"; sleep 1
  press where "name == 'delete'" apple-$look-delete
  # a dictation, with the test input as the microphone
  open_app -testInput "$input"; sleep 1
  wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; sleep 3
  wda tap "name == 'BackButton'"; sleep 1
  field; wda key Raw; sleep 1
  wda key Dictate; sleep 2; shot ours-$look-listening
  wda keyat Stop >"$out/at.txt"; read -r x y <"$out/at.txt"
  ui tap $(python3 -c "print(round($x * 3), round($y * 3))")
  for n in 1 2 3 4 5; do shot ours-$look-stopped-$n; done
done
wda look light
open_app -testDarkKeyboard; wda tap "name == 'darkField'"; use_keyboard; sleep 1; shot ours-dark-in-light
pick_keyboard English; sleep 2; shot apple-dark-in-light
kill $forward 2>/dev/null || true
wda look dark
