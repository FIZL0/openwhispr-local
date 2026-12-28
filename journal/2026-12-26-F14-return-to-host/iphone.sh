# A --then file for tools/device-test.sh: dictate from Messages and Notes, and end up back in the same app each time.
# Nothing is sent: the message stays a draft and is thrown away, and the new note is deleted.
front() { curl -s -m 20 http://127.0.0.1:8100/wda/activeAppInfo | python3 -Ic 'import json, sys; print(json.load(sys.stdin)["value"]["bundleId"])'; }
back_in() {  # back_in BUNDLE SECS: wait until this app is in front again
  local end=$((SECONDS + $2))
  until [ "$(front)" = "$1" ]; do
    [ $SECONDS -lt $end ] || { app_log; tail -8 "$out/app-log.txt"; fail "still in $(front), not back in $1"; }
    sleep 0.5
  done
  say "back in $1"
}
tap_if() { wda tap "type == 'XCUIElementTypeButton' AND name == '$1'" "${2:-2}" 2>/dev/null || true; }
afresh() { open_app -testInput "$input"; sleep 2; }  # no session, and the test input in place of the microphone
new_note() { ui launch com.apple.mobilenotes; sleep 2; wda tap "label == 'New note'"; sleep 2; use_keyboard; }
stop_dictation() { wda seen Stop 3 2>/dev/null || use_keyboard Stop; sleep "${1:-8}"; wda key Stop; sleep 5; }

say "downloading Ribbon 1"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"; sleep 1
if wda wait "label == 'Download Ribbon 1'" 5 2>/dev/null; then
  wda tap "label == 'Download Ribbon 1'"
  wda wait "name == 'status ribbon-1' AND (label CONTAINS 'downloaded' OR label CONTAINS 'in use')" 1200
fi

say "Messages"
afresh
ui open 'sms:+15555550100'; sleep 3
wda tap "name == 'messageBodyField'"; use_keyboard; wda key Raw; sleep 1
wda key Dictate; tap_if Open; shot messages-opened
back_in com.apple.MobileSMS 15
sleep 1; shot messages-back
stop_dictation; shot messages-inserted
wda text "name == 'messageBodyField'" | tee "$out/messages.txt"
grep -q '[a-z]' "$out/messages.txt" || fail "nothing was inserted in Messages"

say "Notes"
afresh; new_note
wda key Dictate; tap_if Open; shot notes-opened
back_in com.apple.mobilenotes 15
sleep 1; shot notes-back
stop_dictation; shot notes-inserted
wda text "type == 'XCUIElementTypeTextView'" | tee "$out/notes.txt"
grep -q '[a-z]' "$out/notes.txt" || fail "nothing was inserted in Notes"
say "a second dictation: a space goes between the two"
wda key Dictate; stop_dictation; shot notes-second
wda text "type == 'XCUIElementTypeTextView'" | tee "$out/notes-second.txt"
grep -q 'difference? Diff' "$out/notes-second.txt" || fail "the two texts are not one space apart"

say "Notes again, with the app not running, and the real microphone"
wda stop $app; sleep 2
use_keyboard  # iOS puts its own keyboard back when the app is closed
wda key Dictate; tap_if Open; tap_if Allow 3
back_in com.apple.mobilenotes 15
sleep 1; shot cold-back
wda seen Discard 3 2>/dev/null || use_keyboard Discard
wda key Discard

say "with Go back by itself off"
open_app; wda tap "name == 'openSettings'"; sleep 1
wda off "type == 'XCUIElementTypeSwitch' AND (name == 'returnsToHost' OR label BEGINSWITH 'Go back')"; sleep 1; shot setting-off
afresh; ui launch com.apple.mobilenotes; sleep 2; use_keyboard
wda key Dictate; tap_if Open; sleep 4; shot swipe-screen
[ "$(front)" = $app ] || fail "it went back with the setting off"
wda tap "label == 'Back to Notes'"
back_in com.apple.mobilenotes 8
wda seen Discard 3 2>/dev/null || use_keyboard Discard
wda key Discard
say "back with the link in the status bar"
# WebDriverAgent's swipes along the bottom edge do not reach iOS's own gesture, so the swipe is not tried here.
afresh; ui launch com.apple.mobilenotes; sleep 2; use_keyboard
wda key Dictate; tap_if Open; sleep 4
ui tap 130 85
back_in com.apple.mobilenotes 8
wda seen Discard 3 2>/dev/null || use_keyboard Discard
wda key Discard
open_app; wda tap "name == 'openSettings'"; sleep 1
wda on "type == 'XCUIElementTypeSwitch' AND (name == 'returnsToHost' OR label BEGINSWITH 'Go back')"

say "from Safari, which has no way back: the swipe screen"
afresh; ui launch com.apple.mobilesafari; sleep 2
wda tap "name == 'TabBarItemTitle' OR label == 'Address' OR name == 'Address'" 10; sleep 1; use_keyboard
wda key Dictate; tap_if Open; sleep 4; shot safari-swipe-screen
[ "$(front)" = $app ] || fail "it left for $(front)"

say "from the app's own field: no screen over it"
afresh; wda tap "name == 'tryField'"; use_keyboard; wda key Dictate; sleep 4; shot own-field
if wda seen 'The microphone is on' 1 2>/dev/null; then fail "the swipe screen covers the app's own field"; fi
app_log; cat "$out/app-log.txt"

say "putting Notes and Messages back"
ui launch com.apple.mobilenotes; sleep 2; shot notes-before-delete
for try in 1 2 3 4 5 6; do  # also the notes of runs that stopped halfway; never one with other words
  case $(wda text "type == 'XCUIElementTypeTextView'" 3 2>/dev/null) in "Diff means comparing"*) ;; *) break ;; esac
  wda tap "label == 'More'"; sleep 1; wda tap "label == 'Delete'"; sleep 3
done
shot notes-after-delete
ui launch com.apple.MobileSMS; sleep 2; shot messages-before-close
tap_if Close; tap_if Cancel; sleep 1; tap_if 'Delete Draft'; sleep 1; shot messages-after-close
