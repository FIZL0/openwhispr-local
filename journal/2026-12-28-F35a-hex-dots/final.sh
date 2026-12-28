# A --then file for tools/device-test.sh: the last check, of the finished code. Frame times of three dictations with nothing
# recording the screen, then screenshots with Reduce Motion: rest, speech, just after Done.
#   tools/device-test.sh --wav /tmp/pauses.wav --then journal/2026-12-28-F35a-hex-dots/final.sh
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
if wda wait "label == 'Download Ribbon 1'" 4 2>/dev/null; then
  wda tap "label == 'Download Ribbon 1'"
  wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200
fi
pymobiledevice3 syslog live --udid "${IFIZBOX_15_UDID:-00008130-0018450C3661001C}" -pn OpenWhisprLocalKeyboard --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
ready() {
  open_app -testInput "$input"; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; sleep 3
  wda tap "name == 'BackButton'"; sleep 1
  wda tap "name == 'tryField'"; use_keyboard; wda key Raw; sleep 1
  wda keyat Dictate >"$out/at.txt"; read -r x y <"$out/at.txt"
  x=$(python3 -c "print(round($x * 3))"); y=$(python3 -c "print(round($y * 3))")
}
motion() {  # on|off
  wda launch com.apple.Preferences; sleep 2
  wda tap "name == 'BackButton'" 1 2>/dev/null || true
  wda tap "label == 'Accessibility'" 10; sleep 2
  wda tap "label == 'Motion'" 10; sleep 1
  wda "$1" "type == 'XCUIElementTypeSwitch' AND label == 'Reduce Motion'"; sleep 1
}
ready
for n in 1 2 3; do ui tap "$x" "$y"; sleep 12; ui tap "$x" "$y"; sleep 5; done
motion on
ready; shot still-rest
ui tap "$x" "$y"; sleep 3; for n in 1 2 3 4 5 6; do shot still-speech-$n; done
ui tap "$x" "$y"; for n in 1 2 3; do shot still-stopped-$n; done
sleep 4
motion off
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -aE 'OpenWhisprLocal.*dots' "$out/syslog.log" >"$out/dots.log"
grep -avE 'heard ' "$out/dots.log"
