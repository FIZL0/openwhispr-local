# A --then file for tools/device-test.sh: dictate from Messages and Notes, and end up back in the same app each time.
# Nothing is sent: the message stays a draft, and is deleted again.
front() { curl -s -m 20 http://127.0.0.1:8100/wda/activeAppInfo | python3 -Ic 'import json, sys; print(json.load(sys.stdin)["value"]["bundleId"])'; }
back_in() {  # back_in BUNDLE SECS: wait until this app is in front again
  local end=$((SECONDS + $2))
  until [ "$(front)" = "$1" ]; do
    [ $SECONDS -lt $end ] || fail "still in $(front), not back in $1"
    sleep 0.5
  done
  say "back in $1"
}
allow_open() { wda tap "type == 'XCUIElementTypeButton' AND name == 'Open'" 3 2>/dev/null || true; }
ready_app() {  # the app afresh with the test input, no session, and a host app that can be dictated into
  open_app -testInput "$input"; sleep 2
}
dictate() {  # dictate NAME BUNDLE: with the keyboard up in the app BUNDLE
  wda key Dictate; allow_open
  sleep 1; shot "$1-app-opened"
  allow_open
  back_in "$2" 15
  sleep 2; shot "$1-back"
  wda seen Stop 10 || use_keyboard Stop
  sleep 8; wda key Stop; sleep 6; shot "$1-inserted"
}

say "downloading Ribbon 1"
open_app; wda tap "name == 'openSettings'"; wda tap "label BEGINSWITH 'Models'"
if wda wait "label == 'Download Ribbon 1'" 5 2>/dev/null; then wda tap "label == 'Download Ribbon 1'"; fi
wda wait "name BEGINSWITH 'status ribbon' AND (value CONTAINS 'ownloaded' OR label CONTAINS 'ownloaded')" 1200

say "Messages"
ready_app
ui open 'sms:+15555550100'; sleep 3; shot messages-before
wda tap "name == 'messageBodyField'"
use_keyboard; wda key Raw; sleep 1
dictate messages com.apple.MobileSMS
wda text "name == 'messageBodyField'" | tee "$out/messages.txt"

say "Notes"
ready_app
ui launch com.apple.mobilenotes; sleep 3; shot notes-first
wda tap "label == 'New Note' OR label == 'New note' OR label == 'Compose'"; sleep 2
use_keyboard; wda key Raw; sleep 1
dictate notes com.apple.mobilenotes
wda text "type == 'XCUIElementTypeTextView'" | tee "$out/notes.txt"
app_log; cat "$out/app-log.txt"

say "Notes again, with the app not running: the real microphone"
wda stop $app; sleep 1
wda key Dictate; allow_open; sleep 1; shot cold-opened
wda tap "type == 'XCUIElementTypeButton' AND name == 'Allow'" 3 2>/dev/null || true
back_in com.apple.mobilenotes 15
sleep 1; shot cold-back
wda key Discard || true

say "with Go back by itself off"
open_app; wda tap "name == 'openSettings'"; sleep 1
wda off "type == 'XCUIElementTypeSwitch' AND (name == 'returnsToHost' OR label BEGINSWITH 'Go back')"; sleep 1; shot setting-off
ready_app
ui launch com.apple.mobilenotes; sleep 2; use_keyboard
wda key Dictate; allow_open; sleep 3; shot swipe-screen
[ "$(front)" = $app ] || fail "it went back with the setting off"
wda tap "label == 'Back to Notes'"
back_in com.apple.mobilenotes 8
wda key Discard || true
open_app; wda tap "name == 'openSettings'"; sleep 1
wda on "type == 'XCUIElementTypeSwitch' AND (name == 'returnsToHost' OR label BEGINSWITH 'Go back')"

say "from the app's own field: no screen over it"
ready_app; wda tap "name == 'tryField'"; use_keyboard; wda key Dictate; sleep 3; shot own-field
app_log; cat "$out/app-log.txt"
