# tools/device-test.sh --then THIS: when the app still records (F38): in a live session, and in a build for people.
. "$(dirname "$then_file")/helpers.sh"
app_runs() { ios15 ps 2>/dev/null | grep -q '"OpenWhisprLocal"'; }
allow_microphone
say "a live session: the app records"
open_app -testKeyboardRecords; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; sleep 3
notes; focus; use_keyboard; known
wda key Dictate; wda seen Discard 5; sleep 3; shot a-live-session
[ -z "$(files | grep -v -F -x -f "$out/known")" ] || fail "the keyboard recorded in a live session"
wda key Discard; sleep 1; wda stop $app; sleep 7
say "without -testKeyboardRecords, as in a build for people: the app is opened"
open_app -testReset; sleep 2; wda stop $app; sleep 7
notes; focus; use_keyboard; app_closed
wda key Dictate; tap_if Open; sleep 4; shot b-as-shipped
app_runs || fail "the app was not opened"
[ -z "$(files)" ] || fail "the keyboard recorded"
