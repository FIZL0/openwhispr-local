# For tools/device-test.sh --then: a real dictation whose keyboard goes away before its text comes turns up in Recent,
# can be copied and pasted, and is gone after Delete.
safari() { ui launch com.apple.mobilesafari; sleep 2; }
field() { wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
say "downloading Ribbon 1"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"
wda tap "label == 'Download Ribbon 1'" 5
wda wait "name BEGINSWITH 'status ribbon' AND (value CONTAINS 'downloaded' OR label CONTAINS 'downloaded')" 900
say "dictating, then leaving before the text comes"
open_app -testInput "$input"; sleep 1
wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
wait_log 'Ribbon 1 loaded' 120
safari; field; use_keyboard
wda key Raw; sleep 1; wda key Dictate; sleep 8; shot dictating
# Ending the session in the app transcribes the recording, with no keyboard on screen to insert it.
ui launch "$app"; sleep 1; wda tap "label == 'End session'"
sleep 40; app_log
wda tap "name == 'BackButton'"; sleep 1
wda tap "name == 'openRecent'"; sleep 2
shot recent-real
wda tap "name == 'copyRecent'"; sleep 1
wda tap "name == 'BackButton'"; sleep 1
wda tap "name == 'tryField'"; sleep 1
wda hold "name == 'tryField'"; sleep 1
wda tap "label == 'Paste'" 5; sleep 1
shot pasted
say "pasted: $(wda text "name == 'tryField'")"
wda tap "name == 'openRecent'"; sleep 1
wda tap "name == 'deleteRecent'"; sleep 1
shot asking
wda tap "label == 'Delete' AND name != 'deleteRecent'"; sleep 2
wda wait "label == 'No recent dictations'" 5
shot recent-gone
