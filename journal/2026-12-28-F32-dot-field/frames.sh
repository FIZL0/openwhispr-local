# A --then file for tools/device-test.sh: the frame times of four dictations in the test app's field, with nothing that
# records or takes a picture. Each tap's time goes in $out/taps.txt.
#   tools/device-test.sh --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav \
#     --then journal/2026-12-28-F32-dot-field/frames.sh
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
wda keyat Dictate >"$out/at.txt"; read -r x y <"$out/at.txt"
x=$(python3 -c "print(round($x * 3))"); y=$(python3 -c "print(round($y * 3))")
for n in 1 2 3 4; do
  echo "dictate $(date +%T.%3N)" >>"$out/taps.txt"; ui tap "$x" "$y"; sleep 10
  echo "stop $(date +%T.%3N)" >>"$out/taps.txt"; ui tap "$x" "$y"; sleep 5
done
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -E 'bars (move|still)|late by' "$out/frames.log" | tee "$out/frame-times.txt"
