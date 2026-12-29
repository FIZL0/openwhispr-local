# A --then file for tools/device-test.sh, F29's own with Done for Stop and a second dictation in Raw at the end: the setup from a fresh install to a dictation in the try-it field, with no
# space, no network and a microphone that is not allowed on the way. It downloads both models (1.8 GB).
#   tools/device-test.sh --then THIS
# Wi-Fi is off for about half a minute, and is turned on again also when a check in between fails.
next() { wda tap "name == 'setupNext'" "${1:-10}"; }
titled() { wda wait "label == '$1' AND type == 'XCUIElementTypeStaticText'" "${2:-10}"; }
start() { wda launch "$app" -testInput "$input" "$@"; sleep 3; }
wifi() {  # on iOS 27 no link opens this page
  wda launch com.apple.Preferences && wda tap "name == 'com.apple.settings.wifi'" &&
    wda "$1" "type == 'XCUIElementTypeSwitch' AND name == 'Wi-Fi'" && sleep 3 &&
    wda wait "type == 'XCUIElementTypeSwitch' AND name == 'Wi-Fi' AND value == '$([ "$1" = on ] && echo 1 || echo 0)'" 5
}
offline() {  # joined with &&: bash ignores `set -e` in what is tested
  start && wda wait "name == 'setupProblem'" 5 && shot c-offline &&
    next && titled 'Allow the microphone' && sleep 2 && shot d-microphone-offline &&
    wda wait "name == 'setupDownload' AND label CONTAINS 'No internet'" 5
}

say "a fresh install"
wda launch "$app" -testReset; sleep 2
ios15 uninstall $app >/dev/null 2>&1
ui install "$ipa" --as-is
start; titled 'Speak instead of typing'; shot a-welcome
start -testFreeSpace 1000000000; next; wda wait "name == 'setupProblem'" 5; shot b-no-space

say "no network"
if wifi off && offline; then ok=1; else ok=0; shot offline-failed; fi
wifi on || wifi on || fail "Wi-Fi is still off on the iPhone"
[ $ok = 1 ] || fail "the steps without a network"

say "the microphone, not allowed at first"
ui launch $app; sleep 8; shot e-microphone
wda wait "name == 'setupDownload' AND label BEGINSWITH 'Downloading'" 30
next; sleep 2; shot f-question
wda dismiss; titled 'The microphone is off'; shot g-microphone-denied
start; titled 'The microphone is off'  # a restart comes back to it
next; sleep 3; shot h-settings-microphone
wda on "type == 'XCUIElementTypeSwitch' AND (name == 'Microphone' OR label == 'Microphone')"; sleep 2
# iOS may remember the keyboard's switch from before the reinstall: note it, and begin with it off.
wda tap "name == 'KEYBOARDS'" 5
say "the keyboard's switch after the reinstall: $(wda text "type == 'XCUIElementTypeSwitch' AND name == '$app.keyboard'")"
shot h2-keyboard-after-reinstall
wda off "type == 'XCUIElementTypeSwitch' AND name == '$app.keyboard'"; sleep 1

say "the keyboard"
start; titled 'Add the keyboard'; shot i-keyboard
next; sleep 3; shot j-settings-page
wda tap "name == 'KEYBOARDS'" 5
# The keyboard alone first, and back: the step has to tick itself.
wda on "type == 'XCUIElementTypeSwitch' AND name == '$app.keyboard'"; sleep 1
ui launch $app; titled 'The keyboard is on'; shot k-keyboard-on
wda tap "name == 'setupOther'"; sleep 3; shot k2-settings-again
wda tap "name == 'KEYBOARDS'" 5 2>/dev/null || true  # Settings may still be on that page
wda on "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true
sleep 1; ui launch $app; sleep 3; shot l-after-full-access
# iOS closes the app when Full Access changes: it then opens at the last step. If not, it is still at this one.
if wda wait "label == 'The keyboard is on'" 2 2>/dev/null; then say "the app stayed open"; next; else say "iOS closed the app"; fi

say "the try-it field"
start; wda wait "name == 'setupTryField'" 1500; sleep 2; shot m-try-it
wda wait "name == 'Next keyboard'" 5  # a keyboard is up without a tap (ours is no XCUIElementTypeKeyboard)
use_keyboard; sleep 1; shot n-try-it-keyboard
wda key Dictate; sleep 8; shot o-speaking
sleep 11; wda key Done
titled "You\\'re all set" 60; sleep 1; shot p-landed
landed=$(wda text "name == 'setupTryField'")
say "in the field: $landed"
case $landed in *'net new code'*) ;; *) fail "the try-it field does not have the dictation" ;; esac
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

say "the try-it field once more, in Raw: the keyboard makes the text itself"
wda launch "$app" -testKeyboardInput "$input"; sleep 2
for step in 1 2 3; do  # the reset above took the models away: they come again
  if wda wait "name == 'setupTryField'" 3 2>/dev/null; then break; fi
  wda tap "name == 'continueSetup'" 5 2>/dev/null || true
  wda tap "name == 'setupNext'" 5 2>/dev/null || true
done
sleep 5; shot t-almost-ready
wda wait "name == 'setupTryField'" 1500; sleep 2
use_keyboard; wda key 'Mode: Polished'; sleep 1; wda key Raw; sleep 1
wda key Dictate; sleep 12; shot u-raw-speaking; sleep 6; wda key Done
titled "You\\'re all set" 60; sleep 1; shot v-raw-landed
say "in the field: $(wda text "name == 'setupTryField'")"
