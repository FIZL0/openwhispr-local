# A --then file for tools/device-test.sh: the waveform in the light, in the test app's field: at rest, listening and
# processing, with the frame times. Safari is no good for this: see README.md.
#   tools/device-test.sh --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav \
#     --then journal/2026-12-28-F32-dot-field/light.sh
look=$(wda look '?')
wda look light
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
if wda wait "label == 'Download Ribbon 1'" 4 2>/dev/null; then
  wda tap "label == 'Download Ribbon 1'"
  wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200
fi
pymobiledevice3 syslog live --udid "${IFIZBOX_15_UDID:-00008130-0018450C3661001C}" --label --out "$out/frames.log" >/dev/null 2>"$out/frames-err.log" &
syslog=$!
open_app -testInput "$input"; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; sleep 3
wda tap "name == 'BackButton'"; sleep 1
wda tap "name == 'tryField'"; use_keyboard; wda key Raw; sleep 1
shot rest
wda key Dictate; sleep 3
for n in 1 2 3; do shot listening-$n; sleep 1; done
wda keyat Stop >"$out/at.txt"; read -r x y <"$out/at.txt"
ui tap $(python3 -c "print(round($x * 3), round($y * 3))")
for n in 1 2 3 4; do shot stopped-$n; done
sleep 4
wda look "$look"
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -E 'bars (move|still)' "$out/frames.log" | tee "$out/frame-times.txt"
