# A --then file for tools/device-test.sh: a picture series of the dictation keyboard while it starts, stops, undoes and
# discards, and while it is tapped fast. It downloads the models when they are not there.
#   tools/device-test.sh --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav \
#     --then journal/2026-12-28-F26a-steady-layout/series.sh
# Taps go by position: finding a key by name takes seconds. Each tap's time goes in $out/taps.txt, in ms.
here=$root/journal/2026-12-28-F26a-steady-layout
field() { ui launch com.apple.mobilesafari; sleep 2; wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
field_text() { wda text "type == 'XCUIElementTypeTextField' AND (name == 'URL' OR label == 'Address' OR name == 'TabBarItemTitle')" 5 | tee "$out/text-$1.txt"; }
download() {  # NAME ID
  if ! wda wait "label == 'Download $1'" 4 2>/dev/null; then return; fi
  wda tap "label == 'Download $1'"
  wda wait "name == 'status $2' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200
}
tap() { echo "$1 $(date +%s%3N)" >>"$out/taps.txt"; ui tap "$2" "$y"; }  # NAME X

say "downloading the models"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
download 'Ribbon 1' ribbon-1
download 'Text Edit 0.8B' openwhispr-text-edit-0.8b-v1-q8_0

say "a session with the test input"
open_app -testInput "$input"; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; sleep 3
field; use_keyboard; wda key Polished; sleep 1; shot ready
read -r x y <<<"$(python3 -I "$here/record.py" main "$out/ready.png")"
[ -n "$y" ] || fail "no Dictate button in ready.png"
side=675 # the middle of Discard and of Undo, before and after the change
say "the Dictate button is at $x $y"

ios15 forward 9100 9100 >"$out/forward.log" 2>&1 & forward=$!
sleep 2
python3 -I "$here/record.py" stream "$out/frames" 240 >"$out/record.log" 2>&1 & recorder=$!
sleep 2
tap dictate "$x"; sleep 10
tap stop "$x"; sleep 6
field_text inserted
tap undo $side; sleep 2
field_text undone
tap dictate2 "$x"; sleep 4
tap discard $side; sleep 3
field_text discarded
tap fast1 "$x"; tap fast2 "$x"; tap fast3 "$x"; sleep 3
tap discard2 $side; sleep 3
field_text end
kill $recorder $forward 2>/dev/null || true
wait $recorder $forward 2>/dev/null || true
shot end
say "$(find "$out/frames" -name '*.jpg' | wc -l) pictures; taps:"; cat "$out/taps.txt"
[ "$(cat "$out/text-inserted.txt")" != "$(cat "$out/text-undone.txt")" ] || fail "Undo changed nothing"
[ "$(cat "$out/text-discarded.txt")" = "$(cat "$out/text-undone.txt")" ] || fail "a discarded dictation left text"
# The fast taps can leave a word more: what was said before the second one is inserted.
