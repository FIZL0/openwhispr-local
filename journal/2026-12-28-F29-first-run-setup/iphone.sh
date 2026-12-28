# A --then file for tools/device-test.sh: the setup from a fresh install to a dictation in the try-it field, with no
# space, no network and a microphone that is not allowed on the way. It downloads both models (1.8 GB).
#   tools/device-test.sh --then THIS
# Wi-Fi is off for about half a minute, and is turned on again also when a check in between fails.
next() { wda tap "name == 'setupNext'" "${1:-10}"; }
titled() { wda wait "label == '$1' AND type == 'XCUIElementTypeStaticText'" "${2:-10}"; }
start() { wda launch "$app" -testInput "$input" "$@"; sleep 3; }
settings() { wda stop com.apple.Preferences; ui open "$1"; sleep 2; }
wifi() {
  settings App-prefs:WIFI
  wda "$1" "type == 'XCUIElementTypeSwitch' AND (name == 'Wi-Fi' OR label == 'Wi-Fi')"; sleep 3
}

say "a fresh install"
wda launch "$app" -testReset; sleep 2
ios15 uninstall $app >/dev/null 2>&1
ui install "$ipa" --as-is
start; titled 'Speak instead of typing'; shot a-welcome
start -testFreeSpace 1000000000; next; wda wait "name == 'setupProblem'" 5; shot b-no-space

say "no network"
wifi off
( set -e
  start; wda wait "name == 'setupProblem'" 5; shot c-offline
  next; titled 'Allow the microphone'; sleep 2; shot d-microphone-offline
  wda wait "name == 'setupDownload' AND label CONTAINS 'No internet'" 5 ) && ok=1 || ok=0
wifi on
[ $ok = 1 ] || fail "the steps without a network"

say "the microphone, not allowed at first"
ui launch $app; sleep 8; shot e-microphone
wda wait "name == 'setupDownload' AND label BEGINSWITH 'Downloading'" 30
next; sleep 2; shot f-question
wda dismiss; titled 'The microphone is off'; shot g-microphone-denied
start; titled 'The microphone is off'  # a restart comes back to it
next; sleep 3; shot h-settings-microphone
wda on "type == 'XCUIElementTypeSwitch' AND (name == 'Microphone' OR label == 'Microphone')"; sleep 2

say "the keyboard"
start; titled 'Add the keyboard'; shot i-keyboard
next; sleep 3; shot j-settings-page
wda tap "name == 'KEYBOARDS'" 5
wda on "type == 'XCUIElementTypeSwitch' AND name == '$app.keyboard'"
wda on "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
sleep 1; ui launch $app; titled 'The keyboard is on'; shot k-keyboard-on
next; sleep 2; shot l-waiting

say "the try-it field"
start; wda wait "name == 'setupTryField'" 1500; sleep 2; shot m-try-it
wda wait "type == 'XCUIElementTypeKeyboard'" 5  # up without a tap
use_keyboard; sleep 1; shot n-try-it-keyboard
wda key Dictate; sleep 8; shot o-speaking
sleep 11; wda key Stop
titled "You're all set" 60; sleep 1; shot p-landed
say "in the field: $(wda text "name == 'setupTryField'")"
wait_log 'dictation polished' 10
next; wda wait "name == 'openSettings'" 5; shot q-home
if wda wait "name == 'continueSetup'" 2 2>/dev/null; then fail "asks to go on with a setup that is done"; fi

say "again from Settings, and left early"
wda tap "name == 'openSettings'"; sleep 1; shot r-settings
wda tap "name == 'openSetup'"; wda wait "name == 'setupTryField'" 10
wda tap "name == 'setupLater'"; wda wait "name == 'openSettings'" 5
wda launch "$app" -testReset; sleep 3
wda tap "name == 'setupLater'"; sleep 1; shot s-left-early
wda wait "name == 'continueSetup'" 5; wda wait "name == 'promptModel'" 5
start; wda wait "name == 'continueSetup'" 5  # it stays left
wda tap "name == 'continueSetup'"; titled 'Speak instead of typing'
app_log; grep -F 'dictation polished' "$out/app-log.txt"
