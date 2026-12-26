# A --then file for tools/device-test.sh: the states of the dictation keyboard on the test iPhone.
# It downloads Ribbon 1 and Text Edit 0.8B when they are not there (an earlier run with --keep leaves them).
#   tools/device-test.sh --wav journal/2026-12-26-F15a-keyboard-on-iphone/filler.wav \
#     --then journal/2026-12-26-F15-keyboard-state/device-test-states.sh
# The --wav is needed: cleanup leaves the bundled sample as it is, and such a text has no Undo.
field() { ui launch com.apple.mobilesafari; sleep 2; wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; }
field_text() { wda text "type == 'XCUIElementTypeTextField' AND (name == 'URL' OR label == 'Address' OR name == 'TabBarItemTitle')" 5 | tee "$out/text-$1.txt"; }
shows() { wda seen "$1" "${2:-10}" || fail "the keyboard does not show '$1'"; }
settings_page() { wda stop com.apple.Preferences; ui open "App-prefs:$app"; sleep 2; }
download() {  # NAME ID
  if ! wda wait "label == 'Download $1'" 4 2>/dev/null; then return; fi
  wda tap "label == 'Download $1'"
  wda wait "name == 'status $2' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200
}

say "downloading the models"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
shot models
download 'Ribbon 1' ribbon-1
download 'Text Edit 0.8B' openwhispr-text-edit-0.8b-v1-q8_0
shot models-after

say "a session with the test input"
open_app -testInput "$input"; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; sleep 3
field; use_keyboard; wda key Polished; shot ready
wda key Dictate; shows 'Listening'; shot listening
sleep 12; wda key Stop; shot processing
shows 'Go back to the words as heard?' 15; shot undo
inserted=$(field_text 1-inserted)
wda key Undo; sleep 1; shot undone
undone=$(field_text 2-undone)
[ "$inserted" != "$undone" ] || fail "Undo changed nothing"
case $undone in 'Um, so I think'*) ;; *) fail "these are not the words as heard: $undone" ;; esac

say "a discarded recording"
wda key Dictate; shows 'Listening'; sleep 3; wda key Discard; sleep 5; shot discarded
[ "$(field_text 3-discarded)" = "$undone" ] || fail "Discard changed the text"

say "Undo leaves the text before it"
wda key Dictate; shows 'Listening'; sleep 9; wda key Stop; shows 'Go back to the words as heard?' 15
wda key Undo; sleep 1; shot undone-after-text
[ "$(field_text 4-undone-after-text)" = "$undone $undone" ] || fail "Undo took too much or too little"

say "typing ends Undo"
wda key Dictate; shows 'Listening'; sleep 9; wda key Stop; shows 'Go back to the words as heard?' 15
wda key Comma; sleep 1; shot typed-after
if wda seen 'Go back to the words as heard?' 1 2>/dev/null; then fail "Undo is still offered after typing"; fi
field_text 5-typed

say "without Full Access"
settings_page; wda tap "name == 'KEYBOARDS'"
wda off "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"; sleep 1; shot full-access-off
wda stop com.apple.Preferences  # so that a page left open can't pass for the one the keyboard opens
field; use_keyboard 'Open Settings'; shot needs-full-access
wda key 'Open Settings'; sleep 3; shot open-settings-no-access; wda wait "name == 'KEYBOARDS'" 5
settings_page; wda tap "name == 'KEYBOARDS'"
wda on "type == 'XCUIElementTypeSwitch' AND label CONTAINS 'Full Access'"
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 4 2>/dev/null || true

say "with the microphone not allowed"
open_app; sleep 1; wda tap "label == 'Debug'"; wda tap "label == 'Start session'"; sleep 2; shot ask-microphone
wda tap "type == 'XCUIElementTypeButton' AND name CONTAINS 'Allow' AND name != 'Allow'" 5 2>/dev/null || true  # not asked again after a run with --keep
sleep 1; shot denied-app
sleep 31  # the keyboard says an error for 30 s, also this one: after that it offers Dictate, which opens the app
field; use_keyboard; wda key Dictate; sleep 3; shot denied-dictate
# When iOS opened the app for it, go back: the keyboard says it then.
field; use_keyboard; shot denied; shows 'Open Settings'
wda key 'Open Settings'; sleep 3; shot open-settings-denied; wda wait "name == 'KEYBOARDS'" 5
field; use_keyboard; shot back-from-settings; shows 'Dictate'
app_log; tail -25 "$out/app-log.txt"
