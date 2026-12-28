# A --then file for tools/device-test.sh: Hex's dots in the test app's field, dark then light: rest, a whole dictation of
# speech with pauses (recorded, with what the keyboard heard in the system log), Stop to processing. Then a dictation with
# nothing recording the screen, for honest frame times, and one with Reduce Motion.
#   python3 speech.py SAMPLE.wav /tmp/pauses.wav
#   tools/device-test.sh --wav /tmp/pauses.wav --then journal/2026-12-28-F35a-hex-dots/dots.sh
rec=$root/journal/2026-12-28-F26a-steady-layout/record.py
look=$(wda look '?')
say "the iPhone's look was $look"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
if wda wait "label == 'Download Ribbon 1'" 4 2>/dev/null; then
  wda tap "label == 'Download Ribbon 1'"
  wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200
fi
pymobiledevice3 syslog live --udid "${IFIZBOX_15_UDID:-00008130-0018450C3661001C}" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!

ready() {  # the session on, the keyboard up in the test app's field; sets x and y of Dictate
  open_app -testInput "$input"; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; sleep 3
  wda tap "name == 'BackButton'"; sleep 1
  wda tap "name == 'tryField'"; use_keyboard; wda key Raw; sleep 1
  wda keyat Dictate >"$out/at.txt"; read -r x y <"$out/at.txt"
  x=$(python3 -c "print(round($x * 3))"); y=$(python3 -c "print(round($y * 3))")
}
tap() { echo "$1 $(date +%s%3N)" >>"$out/taps.txt"; ui tap "$x" "$y"; }
recorded() {  # NAME: a dictation of the whole speech, recorded as pictures
  ios15 forward 9100 9100 >"$out/forward-$1.log" 2>&1 & forward=$!
  sleep 2
  python3 -I "$rec" stream "$out/frames-$1" 40 >"$out/record-$1.log" 2>&1 & recorder=$!
  sleep 2
  tap "$1"; sleep 24
  tap "$1-stop"; sleep 6
  kill $recorder $forward 2>/dev/null || true
  wait $recorder $forward 2>/dev/null || true
}
motion() {  # on|off
  wda launch com.apple.Preferences; sleep 2
  wda tap "name == 'BackButton'" 1 2>/dev/null || true
  wda tap "label == 'Accessibility'" 10; sleep 2
  wda tap "label == 'Motion'" 10; sleep 1
  wda "$1" "type == 'XCUIElementTypeSwitch' AND label == 'Reduce Motion'"; sleep 1
}

for now in dark light; do
  say "$now"
  wda look $now; sleep 1
  ready; shot rest-$now
  recorded $now
  shot after-$now
  tap shots-$now; sleep 3; shot listening-$now-1; shot listening-$now-2; shot listening-$now-3
  tap shots-$now-stop; for n in 1 2 3; do shot stopped-$now-$n; done
  sleep 5
done
say "frame times, with nothing recording"
wda look dark; sleep 1; ready
for n in 1 2 3; do tap quiet$n; sleep 12; tap quiet$n-stop; sleep 5; done
say "with Reduce Motion"
motion on
ready; shot rest-still
recorded still
motion off
wda look "$look"
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -E 'OpenWhisprLocalKeyboard' "$out/syslog.log" | grep -E 'OpenWhisprLocal.*dots' >"$out/dots.log"
grep -vE 'heard ' "$out/dots.log"
