# A --then file for tools/device-test.sh: F26a's picture series (start, stop, insert, undo, discard, fast taps), with the
# iPhone's system log beside it, in which the test build says when the bars' display link starts and stops. Then 6 s at
# rest, and a whole dictation with Reduce Motion.
#   tools/device-test.sh --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav \
#     --then journal/2026-12-28-F26b-flowing-bars/series.sh
pymobiledevice3 syslog live --udid "${IFIZBOX_15_UDID:-00008130-0018450C3661001C}" --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
. "$root/journal/2026-12-28-F26a-steady-layout/series.sh"
echo "rest $(date +%s%3N)" >>"$out/taps.txt"; sleep 6
echo "restend $(date +%s%3N)" >>"$out/taps.txt"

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
tap still "$x"; sleep 6
tap stillstop "$x"; sleep 8
kill $recorder $forward 2>/dev/null || true
wait $recorder $forward 2>/dev/null || true
motion off
kill $syslog 2>/dev/null || true
wait $syslog 2>/dev/null || true
grep -E 'bars (move|still)' "$out/syslog.log" | tee "$out/bars.log"
[ -s "$out/bars.log" ] || fail "the system log has no line about the bars"
