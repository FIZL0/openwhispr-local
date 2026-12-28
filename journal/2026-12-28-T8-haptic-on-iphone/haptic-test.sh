# A --then file for tools/device-test.sh: does the phone play the haptic when a recording begins? No hand is needed:
# the iPhone's own system log is saved while the keyboard dictates from the real microphone.
#   tools/device-test.sh --then journal/2026-12-28-T8-haptic-on-iphone/haptic-test.sh
# The recording is of the room; it is held in memory only and thrown away (Discard).
field() { ui launch com.apple.mobilesafari; sleep 2; wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
mark() { echo "$(date +%H:%M:%S.%3N) $*" | tee -a "$out/marks.log"; }

say "downloading Ribbon 1"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"
if wda wait "label == 'Download Ribbon 1'" 4 2>/dev/null; then
  wda tap "label == 'Download Ribbon 1'"
  wda wait "name BEGINSWITH 'status ribbon' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200
fi

say "a session with the real microphone"
open_app; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
sleep 2; field; use_keyboard; wda key Raw; sleep 1

pymobiledevice3 syslog live --udid "${IFIZBOX_15_UDID:-00008130-0018450C3661001C}" --label --out "$out/syslog.log" >/dev/null 2>"$out/syslog-err.log" &
syslog=$!
sleep 4
mark "quiet, nothing touched"; sleep 5
for n in 1 2 3; do
  mark "Dictate $n"; wda key Dictate; wda seen Listening 10 || fail "the keyboard does not show Listening"
  mark "Listening seen $n"; sleep 4; shot "listening-$n"
  mark "Discard $n"; wda key Discard; sleep 5
done
mark "end"
kill $syslog; wait $syslog 2>/dev/null || true
app_log; tail -15 "$out/app-log.txt"

say "what the iPhone did with the haptic"
grep -E 'muteHaptics|Updating initial mute state|Starting haptic side|played feedback <' "$out/syslog.log" | cut -c12- >"$out/haptic.log" || true
cat "$out/haptic.log"
count() { grep -c -F -- "$1" "$out/haptic.log" || true; }
# iOS logs "played feedback" for a muted haptic too, so the mute state must have been logged, and not be muted.
[ "$(count 'Updating initial mute state')" -ge 1 ] || fail "the log missed where iOS sets the haptic's mute state"
[ "$(count 'muteHaptics: [doMute: 1')" = 0 ] || fail "iOS muted the haptic"
[ "$(count 'played feedback <')" = 3 ] || fail "not one haptic for each of the 3 recordings"
[ "$(count 'Starting haptic side')" = 3 ] || fail "the haptic output did not start for each of the 3 recordings"
