# tools/device-test.sh --then THIS: the dictation keyboard records in Notes with the app closed (F38).
. "$(dirname "$then_file")/helpers.sh"
allow_microphone

say "a take in Notes with the app closed"
notes; focus; use_keyboard; app_closed
wda key Dictate; wda seen Discard 5; sleep 5; shot 20-recording
wda key Done; sleep 1.5; shot 21-recorded
app_closed; [ "$(front)" = com.apple.mobilenotes ] || fail "Notes is not in front"
new_wav take

say "Home in the middle of a take"
known; wda key Dictate; wda seen Discard 5; sleep 4
ui home; sleep 5; new_wav home; a=$(seconds home); sleep 10; pull_wav home-later
[ "$(seconds home-later)" = "$a" ] || fail "the take went on after Home"
notes; focus; sleep 1
shot 30-after-home; ui source > "$out/30-after-home.xml"; sleep 8; pull_wav home-back
[ "$(seconds home-back)" = "$a" ] || fail "the take went on after the return"

say "another app in the middle of a take"
wda seen Polished 3 || use_keyboard
known; wda key Dictate; wda seen Discard 5; sleep 4
ui launch com.apple.mobilesafari; sleep 4; new_wav switch; a=$(seconds switch); sleep 10
notes; focus; sleep 1; shot 40-after-switch; sleep 8; pull_wav switch-back
[ "$(seconds switch-back)" = "$a" ] || fail "the take went on after the return"

say "Discard leaves nothing, and the next take works"
wda seen Polished 3 || use_keyboard
known; wda key Dictate; wda seen Discard 5; sleep 2; wda key Discard; sleep 1
[ -z "$(files | grep -v -F -x -f "$out/known")" ] || fail "Discard left a recording"
wda key Dictate; wda seen Discard 5; sleep 2; wda key Done; sleep 1.5; new_wav again
app_closed

say "Recent in the app has them, and a live session still records in the app"
open_app; sleep 2; shot 50-app
known; files | grep -c . | xargs echo "recordings:"
