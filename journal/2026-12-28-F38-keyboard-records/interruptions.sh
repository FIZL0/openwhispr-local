# tools/device-test.sh --then THIS: what else is on the screen after a take, and a timer that rings in one (F38).
. "$(dirname "$then_file")/helpers.sh"
# Clock offers the last length used, 45 s here: look at timer.png when this fails.
timer() { ui launch com.apple.mobiletimer; sleep 1; wda tap "name == 'Timers' AND type == 'XCUIElementTypeButton'" 5; sleep 1; ui tap 1010 1464; T=$SECONDS; sleep 1; shot timer; }
ring() { while [ $((SECONDS - T)) -lt $((44 + $1)) ]; do sleep 1; done; }
if [ -z "${ONLY_TIMER:-}" ]; then
shot a-before
allow_microphone
shot b-after-session
say "Safari and back, with no take"
ui launch com.apple.mobilesafari; sleep 3; shot c-safari; notes; focus; use_keyboard; shot d-notes
say "a take, then Safari"
wda key Dictate; wda seen Discard 5; sleep 3; wda key Done; sleep 2; shot e-taken
ui launch com.apple.mobilesafari; sleep 3; shot f-safari; notes; focus; use_keyboard; shot g-notes
say "Safari in the middle of a take"
wda key Dictate; wda seen Discard 5; sleep 3
ui launch com.apple.mobilesafari; sleep 1; shot h-safari; sleep 5; shot i-safari; notes; focus; shot j-notes
else allow_microphone; new_note; fi
say "a timer rings in a take"
timer; notes; focus; wda seen Polished 3 || use_keyboard; known
[ $((SECONDS - T)) -lt 40 ] || fail "too late for the timer"
wda key Dictate; ring 4; shot k-ringing; new_wav timer; a=$(seconds timer)
ui tap 1033 175; sleep 10; shot l-stopped; pull_wav timer-later
[ "$(seconds timer-later)" = "$a" ] || fail "the take went on after the alarm"
wda seen Polished 3 || use_keyboard
known; wda key Dictate; wda seen Discard 5; sleep 3; wda key Done; sleep 1.5; new_wav after-timer
