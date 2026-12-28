# A --then file for tools/device-test.sh: one dictation long enough that processing takes over 3 s, so that "Taking
# longer than usual…" shows. Make the wav first (filler.wav 10 times over, 79 s):
#   ffmpeg -stream_loop 9 -i journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav -c copy ios/build/long.wav
#   OWL_INPUT_WAIT=240 tools/device-test.sh --wav ios/build/long.wav --then journal/2026-12-28-F26b-flowing-bars/slow.sh
here=$root/journal/2026-12-28-F26a-steady-layout
field() { ui launch com.apple.mobilesafari; sleep 2; wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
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
open_app -testInput "$input"; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; sleep 3
field; use_keyboard; wda key Polished; sleep 1; shot ready
read -r x y <<<"$(python3 -I "$here/record.py" main "$out/ready.png")"
[ -n "$y" ] || fail "no Dictate button in ready.png"
tap dictate "$x"; sleep 82
ios15 forward 9100 9100 >"$out/forward.log" 2>&1 & forward=$!
sleep 2
python3 -I "$here/record.py" stream "$out/frames" 60 >"$out/record.log" 2>&1 & recorder=$!
sleep 2
tap stop "$x"; sleep 20
kill $recorder $forward 2>/dev/null || true
wait $recorder $forward 2>/dev/null || true
app_log; grep 'dictation polished' "$out/app-log.txt"
