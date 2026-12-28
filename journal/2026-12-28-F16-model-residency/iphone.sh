# For tools/device-test.sh --then: the cleanup model leaves memory when idle, a memory warning drops both models, and a
# damaged Ribbon 1 is offered for download again.
#   tools/device-test.sh --then journal/2026-12-28-F16-model-residency/iphone.sh
# With ONLY=damaged in the environment it runs just the last part, the damaged Ribbon 1.
udid=${IFIZBOX_15_UDID:-00008130-0018450C3661001C}
A=$out/app-log.txt
count() { app_log; grep -c -F -- "$1" "$A" || true; }
field() { ui launch com.apple.mobilesafari; sleep 2; wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
warn() { pymobiledevice3 notification post --udid "$udid" com.ryha.openwhisprlocal.test.memory-warning; }
download() {  # NAME ID
  wda tap "label == 'Download $1'" 5
  local end=$((SECONDS + 1200))
  # WebDriverAgent sometimes ends during a long download: start it again and bring the app back.
  until wda wait "name == 'status $2' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 10 2>/dev/null; do
    [ $SECONDS -lt $end ] || fail "$1 was not downloaded"
    wda wait "name == 'status $2'" 2 >/dev/null 2>&1 || { ui up || true; ui launch "$app" || true; sleep 2; }
  done
}
dictate() {  # dictate NAME: with the keyboard up, one Polished dictation of the test input
  local n; n=$(count 'recorded')
  wda key Dictate; sleep 18; wda key Stop; sleep 6; shot "$1"
  [ "$(count 'recorded')" -gt "$n" ] || fail "no dictation: $1"
}

if [ "${ONLY:-}" != damaged ]; then
say "downloading the models"
open_app; wda tap "name == 'openSettings'"; sleep 1; ui swipe 589 1900 589 900 0.4; sleep 1; shot settings-cleanup
wda tap "name == 'cleanupIdleTimeout'"; sleep 1; wda tap "label == '2 minutes'" 5; sleep 1; shot settings-2-minutes
ui swipe 589 900 589 1900 0.3; sleep 1
wda tap "label BEGINSWITH 'Models'"; sleep 1
download 'Ribbon 1' ribbon-1
download 'Text Edit 0.8B' openwhispr-text-edit-0.8b-v1-q8_0

say "a dictation, 2 minutes idle, and one more"
open_app -testInput "$input"; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
wait_log 'Ribbon 1 loaded' 120
field; use_keyboard; wda key Polished
dictate first
[ "$(count ' dropped')" = 0 ] || fail "dropped too soon"
wait_log 'Text Edit 0.8B dropped' 140
field; use_keyboard; dictate after-idle
[ "$(count 'Text Edit 0.8B loaded')" = 2 ] || fail "it was not loaded again"

say "a memory warning with nothing running"
warn; wait_log 'Ribbon 1 not loaded' 20
[ "$(count 'Text Edit 0.8B dropped')" = 2 ] || fail "the cleanup model stayed"
field; use_keyboard; dictate after-warning   # inside the minute: Ribbon 1 loads when needed, the text is raw
sleep 60; field; use_keyboard; dictate cooled-down
[ "$(count 'Text Edit 0.8B loaded')" = 3 ] || fail "it did not come back"

say "a memory warning while recording"
wda key Dictate; sleep 5; warn; sleep 14; wda key Stop; sleep 8; shot warned-recording
else
say "downloading Ribbon 1"
open_app; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
download 'Ribbon 1' ribbon-1
fi

say "a damaged Ribbon 1"
open_app -testInput "$input" -testDamageRibbon; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
wait_log 'Ribbon 1 is damaged and has to be downloaded again: Encoder.mlmodelc' 30
wda tap "name == 'BackButton'"; wda tap "name == 'openSettings'"; sleep 1; wda tap "label BEGINSWITH 'Models'"; sleep 1
shot damaged; wda wait "label == 'Download Ribbon 1'" 5
app_log; cat "$A"
