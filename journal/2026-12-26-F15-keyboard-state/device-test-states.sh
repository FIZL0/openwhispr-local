# A --then file for tools/device-test.sh: the states of the dictation keyboard on the test iPhone.
address="type == 'XCUIElementTypeTextField' AND (name == 'URL' OR label == 'Address' OR name == 'TabBarItemTitle')"
field() { ui launch com.apple.mobilesafari; sleep 2; wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
download() {  # NAME ID
  wda tap "label == 'Download $1'" 10
  wda wait "name == 'status $2' AND (value CONTAINS 'ownloaded' OR label CONTAINS 'ownloaded')" 1200
}
say "downloading the models"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"
if wda wait "label == 'Download Ribbon 1'" 4 2>/dev/null; then download 'Ribbon 1' ribbon-1; fi
shot models
small=$(wda text "label BEGINSWITH 'Download ' AND label CONTAINS '0.8B'" 4 2>/dev/null || true)
if [ -n "$small" ]; then
  wda tap "label BEGINSWITH 'Download ' AND label CONTAINS '0.8B'"
  for i in $(seq 120); do
    if ! wda wait "label BEGINSWITH 'Pause '" 1 2>/dev/null; then break; fi
    sleep 5
  done
fi
sleep 3; shot models-after

say "a session with the test input"
open_app -testInput "$input"; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; sleep 3
field; use_keyboard; shot ready
wda key Dictate; sleep 2; shot listening
sleep 12; wda key Stop; shot processing; sleep 3; shot undo
wda text "$address" 5 | tee "$out/text-1-inserted.txt" || true
wda key Undo; sleep 1; shot undone
wda text "$address" 5 | tee "$out/text-2-undone.txt" || true
say "a discarded recording"
wda key Dictate; sleep 4; wda key Discard; sleep 4; shot discarded
wda text "$address" 5 | tee "$out/text-3-discarded.txt" || true
say "undo after the text changed"
wda key Dictate; sleep 6; wda key Stop; sleep 4; shot undo-2; wda key Comma; sleep 1; shot typed-after
app_log; cat "$out/app-log.txt"

page() { wda stop com.apple.Preferences; ui open "App-prefs:$app"; sleep 2; }
say "without Full Access"
page; wda tap "name == 'KEYBOARDS'"
wda off "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"; sleep 1; shot full-access-off
field; use_keyboard; shot needs-full-access
wda key 'Open Settings'; sleep 3; shot open-settings-1
page; wda tap "name == 'KEYBOARDS'"
wda on "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true

say "with the microphone not allowed"
open_app; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; sleep 1
wda tap "type == 'XCUIElementTypeButton' AND (name CONTAINS 'Allow' AND name != 'Allow')" 4 2>/dev/null || true
page; shot app-page
wda off "type == 'XCUIElementTypeSwitch' AND label == 'Microphone'" || true
open_app; field; use_keyboard; wda key Dictate; sleep 2
wda tap "type == 'XCUIElementTypeButton' AND name == 'Open'" 3 2>/dev/null || true
sleep 3; shot denied-app
ui launch com.apple.mobilesafari; sleep 2; shot denied-back
use_keyboard || true
shot denied
wda key 'Open Settings'; sleep 3; shot open-settings-2
app_log; tail -15 "$out/app-log.txt"
